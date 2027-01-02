package app.sorted;

import android.app.*;
import android.content.*;
import android.content.pm.*;
import android.hardware.biometrics.*;
import android.net.Uri;
import android.os.*;
import android.provider.*;
import android.util.Log;
import android.view.View;
import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import java.io.File;
import java.util.*;

/** The window for the screens, and what only a window can do: pickers, permissions, settings pages and the camera. */
public class MainActivity extends FlutterActivity {
    static final Set<String> ASKS = new HashSet<String>(Arrays.asList("opening", "pick", "askSms", "askPost", "askNotifications", "appInfo", "battery", "clock", "addReceipt", "theme", "photo", "unlock", "offered", "pinWidget", "order", "addTile", "secure"));
    private static final int POST = 5, SMS = 6, CAMERA = 20, PICTURE = 21, PHOTO = 22, LOCK = 23;
    /** What a chosen file is for. The numbers are request codes. */
    private static final List<String> PICKS = Arrays.asList("make", "open", "update", "copy", "papers", "bring", "backup", "file", "homeMake", "homeOpen");
    private volatile String page = "";
    /** Files that another app shared, each with its name, until Dart asks for them. */
    private final List<Object> files = Collections.synchronizedList(new ArrayList<Object>());
    private boolean light;
    private String copy, receiptFor, photo;
    private Uri shot;

    @Override public FlutterEngine provideFlutterEngine(Context c) { return Engine.get(c); }

    @Override protected void onCreate(Bundle b) {
        light = Phone.light(this);
        Engine.screen = this;
        super.onCreate(b);
        background(light);
        opening(light, Phone.follows(this));
        secure(Phone.prefs(this).getBoolean("secure", false));
        // Without this, Android lays a grey veil over the whole app after a key press on a keyboard.
        View all = findViewById(FLUTTER_VIEW_ID);
        if (all != null && Build.VERSION.SDK_INT >= 26) all.setDefaultFocusHighlightEnabled(false);
        if (b == null) page(getIntent()); else { copy = b.getString("copy"); receiptFor = b.getString("receiptFor"); shot = b.getParcelable("shot"); photo = b.getString("photo"); }
        if (b == null) offered(getIntent());
        tell("show");
    }
    @Override protected void onDestroy() { super.onDestroy(); if (Engine.screen == this) { Engine.screen = null; Engine.rest(); } }
    @Override protected void onSaveInstanceState(Bundle b) { super.onSaveInstanceState(b); b.putString("copy", copy); b.putString("receiptFor", receiptFor); b.putParcelable("shot", shot); b.putString("photo", photo); }

    private void tell(String what, Object... with) { Engine.ask(getApplicationContext(), what, Arrays.asList(with), null); }
    private void background(boolean light) { getWindow().setBackgroundDrawable(new android.graphics.drawable.ColorDrawable(light ? 0xFFF4F5F8 : 0xFF12151C)); }

    @Override protected void onResume() {
        super.onResume();
        // Some phones stop the listener when they clean up apps. This asks Android to start it again.
        try { android.service.notification.NotificationListenerService.requestRebind(new ComponentName(this, Listener.class)); } catch (RuntimeException e) { /* not allowed yet */ }
    }

    /** A notification opens the app at a page. Anything else in the intent is ignored. */
    private void page(Intent i) { String p = i == null ? null : i.getStringExtra("page"), tag = i == null ? null : i.getStringExtra("tag"); if (tag != null) getSystemService(android.app.NotificationManager.class).cancel(tag, 1); if (p != null && p.matches("review|add|quick|gaps|pay|photo|find|plan|home|today|renewals|week|payday|shared|ahead|tax|car|ours|settle|askhome|(entry|renew|fill):[0-9a-z-]+")) page = p; }
    @Override protected void onNewIntent(Intent i) { super.onNewIntent(i); page(i); offered(i); }

    /** A finance.json opened or shared to this app, such as the monthly update in Drive. Any app can send one, so nothing is taken in without a yes. */
    private void offered(Intent i) {
        if (i == null || (i.getFlags() & Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return;
        String type = String.valueOf(i.getType());
        if ((Intent.ACTION_SEND.equals(i.getAction()) || Intent.ACTION_SEND_MULTIPLE.equals(i.getAction())) && !type.equals("application/json")) { shared(i); return; }
        final Uri u = Intent.ACTION_VIEW.equals(i.getAction()) ? i.getData() : Intent.ACTION_SEND.equals(i.getAction()) ? (Uri) i.getParcelableExtra(Intent.EXTRA_STREAM) : null;
        if (u == null || !"content".equals(u.getScheme())) return;
        String n = nameOf(u);
        new android.app.AlertDialog.Builder(this).setTitle("Load this update?").setMessage((n == null ? "This file" : n) + "\n\nIts changes are added to your data. Your own edits stay unless the file has a newer version of the same item. Only load a file you asked for.")
            .setNegativeButton("Cancel", null).setPositiveButton("Load", new DialogInterface.OnClickListener() { public void onClick(DialogInterface x, int w) { tell("picked", "update", u.toString(), "", "", ""); } }).show();
    }

    private String nameOf(Uri u) {
        try { android.database.Cursor q = getContentResolver().query(u, new String[]{OpenableColumns.DISPLAY_NAME}, null, null, null); if (q != null) try { if (q.moveToFirst()) return q.getString(0); } finally { q.close(); } } catch (RuntimeException e) { /* the name is only for show */ }
        return null;
    }

    /** Statements, bills and screenshots. Dart reads them and asks what to do. A file of this app itself is never taken from another app. */
    private void shared(Intent i) {
        List<Uri> l = new ArrayList<Uri>();
        if (Intent.ACTION_SEND.equals(i.getAction())) { Uri u = i.getParcelableExtra(Intent.EXTRA_STREAM); if (u != null) l.add(u); }
        else { List<Uri> m = i.getParcelableArrayListExtra(Intent.EXTRA_STREAM); if (m != null) l.addAll(m); }
        files.clear();
        for (Uri u : l) {
            if (files.size() == 12 || u == null || !"content".equals(u.getScheme()) || String.valueOf(u.getAuthority()).startsWith(getPackageName())) continue;
            String n = nameOf(u); files.add(Arrays.<Object>asList(u.toString(), n == null ? "Shared file" : n));
        }
        if (!l.isEmpty()) page = "offered";
    }

    /** Dart asks on another thread. Only "opening" and "offered" have an answer; the rest comes back later as an event of its own. */
    Object call(final String name, final List<?> a) throws NoSuchMethodException {
        if (name.equals("opening")) { String p = page; page = ""; return p; }
        if (name.equals("offered")) { List<Object> l = new ArrayList<Object>(files); files.clear(); return l; }
        if (!ASKS.contains(name)) throw new NoSuchMethodException(name);
        runOnUiThread(new Runnable() { public void run() {
            try { act(name, a); } catch (ActivityNotFoundException e) { Log.w("Sorted", "nothing on this phone for " + name); }
        }});
        return null;
    }
    private void act(String name, List<?> a) {
        switch (name) {
            case "pick": pick(Phone.text(a, 0), Phone.text(a, 1), Phone.text(a, 2)); break;
            case "askSms": requestPermissions(new String[]{Sms.READ, Sms.RECEIVE}, SMS); break;
            case "askPost":
                // Android asks once. After a refusal only its settings page can turn notifications on.
                if (Build.VERSION.SDK_INT >= 33 && Phone.yes(a, 0) && checkSelfPermission("android.permission.POST_NOTIFICATIONS") != PackageManager.PERMISSION_GRANTED) requestPermissions(new String[]{"android.permission.POST_NOTIFICATIONS"}, POST);
                else open(new Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, getPackageName()));
                break;
            case "askNotifications": open(new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)); break;
            case "appInfo": open(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", getPackageName(), null))); break;
            case "battery": open(new Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)); break;
            case "clock":
                new android.app.TimePickerDialog(this, new android.app.TimePickerDialog.OnTimeSetListener() { public void onTimeSet(android.widget.TimePicker v, int h, int m) { tell("clock", h, m); } },
                    (int) Phone.number(a, 0), (int) Phone.number(a, 1), android.text.format.DateFormat.is24HourFormat(this)).show();
                break;
            case "addReceipt": addReceipt(Phone.text(a, 0), Phone.yes(a, 1)); break;
            case "photo": photo(); break;
            case "unlock": unlock(Phone.text(a, 0)); break;
            case "pinWidget": android.appwidget.AppWidgetManager.getInstance(this).requestPinAppWidget(Widget.named(this, Phone.text(a, 0)), null, null); break;
            // Where the order of notifications is chosen. Not every phone has this page.
            case "order": open(new Intent("android.settings.NOTIFICATION_SETTINGS")); break;
            case "addTile": if (Build.VERSION.SDK_INT >= 33) Tile.ask(this); break;
            case "theme": theme(Phone.yes(a, 0), Phone.yes(a, 1)); break;
            case "secure": Phone.prefs(this).edit().putBoolean("secure", Phone.yes(a, 0)).apply(); secure(Phone.yes(a, 0)); break;
            default:
        }
    }
    private void open(Intent i) { try { startActivity(i); } catch (ActivityNotFoundException e) { startActivity(new Intent(Settings.ACTION_SETTINGS)); } }
    @Override public void onRequestPermissionsResult(int rq, String[] p, int[] r) { super.onRequestPermissionsResult(rq, p, r); tell(rq == SMS ? "smsAsked" : "rights"); }

    /** Remembers the look for the opening screen, which Android draws before the app does. */
    private void theme(boolean on, boolean follow) {
        if (on != light) { light = on; background(on); }
        opening(on, follow);
    }
    private void opening(boolean on, boolean follow) {
        // Android 12 and newer draw the opening screen themselves, and can be told which colours to use next time.
        if (Build.VERSION.SDK_INT >= 31) getSplashScreen().setSplashScreenTheme(follow ? R.style.App : on ? R.style.Light : R.style.Dark);
    }

    /** Leaves this window out of the recent apps and out of screenshots. */
    private void secure(boolean on) { if (on) getWindow().addFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE); else getWindow().clearFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE); }

    // ---- Files ----
    private static String type(String name) {
        return name.endsWith(".pdf") ? "application/pdf" : name.endsWith(".xlsx") ? "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" : "application/zip";
    }
    /** "file" is a place for a paper that the app made. "make" and "open" choose the shared file, "update" one to add to it, and "copy" a place for a separate file. "papers" is the place for a copy of the documents, "bring" such a copy, and "backup" the place for the backup. */
    private void pick(String kind, String name, String which) {
        boolean locked = kind.equals("backup") || kind.equals("homeMake"), make = kind.equals("make") || kind.equals("copy") || kind.equals("papers") || kind.equals("file") || locked, keep = kind.equals("make") || kind.equals("open") || kind.equals("papers") || kind.equals("homeOpen") || locked;
        Intent i = new Intent(make ? Intent.ACTION_CREATE_DOCUMENT : Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(locked ? "application/octet-stream" : kind.equals("papers") ? "application/zip" : kind.equals("file") ? type(name) : make ? "application/json" : "*/*");
        if (make) i.putExtra(Intent.EXTRA_TITLE, name);
        if (keep) i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
        copy = which;
        startActivityForResult(i, PICKS.indexOf(kind) + 1);
    }
    @Override protected void onActivityResult(int rq, int rs, Intent d) {
        super.onActivityResult(rq, rs, d);
        if (rq == CAMERA) { if (rs == RESULT_OK) receipt(shot, true); else drop(shot); shot = null; return; }
        if (rq == PHOTO) { taken(rs == RESULT_OK); return; }
        if (rq == LOCK) { tell("unlocked", rs == RESULT_OK ? "open" : "refused"); return; }
        Uri u = rs == RESULT_OK && d != null ? d.getData() : null;
        if (u == null) { String k = rq < 1 || rq > PICKS.size() ? "" : PICKS.get(rq - 1); if (k.equals("file") || k.startsWith("home")) tell("picked", k, "", "", "", ""); return; }
        if (rq == PICTURE) { receipt(u, false); return; }
        if (rq < 1 || rq > PICKS.size()) return;
        String kind = PICKS.get(rq - 1), refused = "";
        if (kind.equals("make") || kind.equals("open") || kind.equals("papers") || kind.equals("backup") || kind.startsWith("home")) try { getContentResolver().takePersistableUriPermission(u, Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION); } catch (SecurityException e) { refused = "once"; }
        tell("picked", kind, u.toString(), String.valueOf(u.getAuthority()), refused, copy);
    }

    // ---- Documents ----
    /** The camera writes into the app's own folder, so that a photo of an ID never shows up in the gallery. */
    private void photo() {
        File d = new File(getCacheDir(), "shots"), f = new File(d, System.currentTimeMillis() + ".jpg");
        d.mkdirs(); File[] old = d.listFiles(); if (old != null) for (File x : old) x.delete();
        photo = f.getPath();
        try {
            Uri u = androidx.core.content.FileProvider.getUriForFile(this, getPackageName() + ".shots", f);
            Intent i = new Intent(MediaStore.ACTION_IMAGE_CAPTURE).putExtra(MediaStore.EXTRA_OUTPUT, u).addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_READ_URI_PERMISSION);
            i.setClipData(ClipData.newRawUri("", u));
            startActivityForResult(i, PHOTO);
        } catch (RuntimeException e) { photo = null; Log.w("Sorted", "no camera"); tell("photo", "", "none"); }
    }
    private void taken(final boolean ok) {
        final String at = photo; photo = null;
        new Thread(new Runnable() { public void run() {
            byte[] b = null; File f = at == null ? null : new File(at);
            if (ok && f != null) try { b = Receipts.page(getApplicationContext(), Receipts.bytes(f)); } catch (Exception e) { Log.w("Sorted", "photo not read"); }
            if (f != null) f.delete();
            tell("photo", b == null ? "" : b, ok ? "" : "off");
        }}).start();
    }

    /** Asks for a fingerprint, a face or the screen lock. "none" when the phone has no lock at all. */
    private void unlock(String title) {
        KeyguardManager k = (KeyguardManager) getSystemService(KEYGUARD_SERVICE);
        if (!k.isDeviceSecure()) { tell("unlocked", "none"); return; }
        if (Build.VERSION.SDK_INT < 29) { startActivityForResult(k.createConfirmDeviceCredentialIntent(title, null), LOCK); return; }
        BiometricPrompt.Builder b = new BiometricPrompt.Builder(this).setTitle(title);
        if (Build.VERSION.SDK_INT >= 30) b.setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_WEAK | BiometricManager.Authenticators.DEVICE_CREDENTIAL); else b.setDeviceCredentialAllowed(true);
        b.build().authenticate(new CancellationSignal(), getMainExecutor(), new BiometricPrompt.AuthenticationCallback() {
            @Override public void onAuthenticationSucceeded(BiometricPrompt.AuthenticationResult r) { tell("unlocked", "open"); }
            @Override public void onAuthenticationError(int code, CharSequence why) { tell("unlocked", "refused"); }
        });
    }

    // ---- Receipts ----
    private void drop(Uri u) { if (u != null) try { getContentResolver().delete(u, null, null); } catch (RuntimeException e) { /* already gone */ } }
    /** The camera writes into a picture this app makes in the gallery. It is removed again once the app has its own copy. */
    private void addReceipt(String id, boolean camera) {
        receiptFor = id; shot = null;
        try {
            Intent i;
            if (camera) {
                ContentValues v = new ContentValues(); v.put("_display_name", "receipt-" + System.currentTimeMillis() + ".jpg"); v.put("mime_type", "image/jpeg");
                shot = getContentResolver().insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, v); if (shot == null) return;
                i = new Intent(MediaStore.ACTION_IMAGE_CAPTURE).putExtra(MediaStore.EXTRA_OUTPUT, shot).addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_READ_URI_PERMISSION);
                i.setClipData(ClipData.newRawUri("", shot));
            } else i = new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*");
            startActivityForResult(i, camera ? CAMERA : PICTURE);
        } catch (RuntimeException e) { drop(shot); shot = null; Log.w("Sorted", "no camera or picture picker"); }
    }
    private void receipt(final Uri u, final boolean camera) {
        final String id = receiptFor; if (id == null || u == null) return;
        new Thread(new Runnable() { public void run() {
            boolean ok = false;
            try { Receipts.save(getApplicationContext(), id, u); ok = true; } catch (Exception e) { Log.w("Sorted", "receipt not saved"); }
            if (camera) drop(u);
            tell("receipt", id, ok);
        }}).start();
    }
}
