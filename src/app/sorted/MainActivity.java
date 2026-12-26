package app.sorted;

import android.app.Activity;
import android.content.*;
import android.content.pm.*;
import android.net.Uri;
import android.os.*;
import android.provider.*;
import android.webkit.*;
import java.util.*;
import org.json.*;

public class MainActivity extends Activity {
    private WebView web;
    private String copy;
    private volatile String page = "";
    private static final String PAGE = "file:///android_asset/index.html";

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        light = getPreferences(0).getBoolean("light", false);
        web = new WebView(this); web.setHapticFeedbackEnabled(true); web.setOverScrollMode(android.view.View.OVER_SCROLL_NEVER);
        bars(light);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true); s.setDomStorageEnabled(true);
        s.setAllowContentAccess(false); s.setGeolocationEnabled(false); s.setTextZoom(100);
        web.setWebViewClient(new WebViewClient() {
            @Override public boolean shouldOverrideUrlLoading(WebView v, String url) { return true; }
        });
        web.addJavascriptInterface(new Bridge(), "Phone");
        if (b == null) page(getIntent()); else { receiptFor = b.getString("receiptFor"); shot = b.getParcelable("shot"); }
        android.widget.FrameLayout f = new android.widget.FrameLayout(this); f.addView(web); cover(f);
        setContentView(f);
        Sms.work.execute(new Runnable() { public void run() { Alerts.warm(getApplicationContext()); } });
        web.loadUrl(PAGE);
        if (b == null) offered(getIntent());
    }

    private boolean light; private volatile float mid; private android.view.View logo;
    /** The same logo in the same place as Android's own opening screen, until the page has drawn it too. */
    private void cover(final android.widget.FrameLayout f) {
        final float d = getResources().getDisplayMetrics().density; final int n = Math.round((light ? 240 : 288) * d);
        android.widget.ImageView i = new android.widget.ImageView(this); i.setImageResource(R.drawable.fg);
        if (light) {
            android.graphics.drawable.GradientDrawable g = new android.graphics.drawable.GradientDrawable(); g.setShape(android.graphics.drawable.GradientDrawable.OVAL); g.setColor(0xFF12151C);
            i.setBackground(new android.graphics.drawable.InsetDrawable(g, Math.round(40 * d))); i.setPadding(0, 0, 0, 0);
        }
        logo = i; f.addView(i, new android.widget.FrameLayout.LayoutParams(n, n, android.view.Gravity.CENTER));
        f.addOnLayoutChangeListener(new android.view.View.OnLayoutChangeListener() { public void onLayoutChange(android.view.View v, int l, int t, int r, int b, int ol, int ot, int or, int ob) {
            int[] at = new int[2]; f.getLocationOnScreen(at); android.util.DisplayMetrics m = new android.util.DisplayMetrics(); getWindowManager().getDefaultDisplay().getRealMetrics(m);
            float y = multi() ? 0 : m.heightPixels / 2f - (at[1] + (b - t) / 2f); mid = y / d; if (logo != null) logo.setTranslationY(y);
        }});
        main.postDelayed(uncover, 4000);
    }
    private boolean multi() { try { return (Boolean) Activity.class.getMethod("isInMultiWindowMode").invoke(this); } catch (Exception e) { return false; } }
    private final Runnable uncover = new Runnable() { public void run() { if (logo != null) { ((android.view.ViewGroup) logo.getParent()).removeView(logo); logo = null; } } };

    private void bars(boolean light) {
        int c = light ? 0xFFF4F5F8 : 0xFF12151C;
        web.setBackgroundColor(c);
        getWindow().setBackgroundDrawable(new android.graphics.drawable.ColorDrawable(c));
        getWindow().setStatusBarColor(c); getWindow().setNavigationBarColor(light ? 0xFFFFFFFF : 0xFF1C1F27);
        // 0x10 is SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR, added in Android 8.
        getWindow().getDecorView().setSystemUiVisibility(light ? android.view.View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | 0x10 : 0);
    }

    /** A finance.json opened or shared to this app, such as the monthly update in Drive. Any app can send one, so nothing is taken in without a yes. */
    private void offered(Intent i) {
        if (i == null || (i.getFlags() & Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return;
        Uri at = Intent.ACTION_VIEW.equals(i.getAction()) ? i.getData() : Intent.ACTION_SEND.equals(i.getAction()) ? (Uri) i.getParcelableExtra(Intent.EXTRA_STREAM) : null;
        if (at == null || !"content".equals(at.getScheme())) return;
        final Uri u = at; String n = null;
        try { android.database.Cursor q = getContentResolver().query(u, new String[]{OpenableColumns.DISPLAY_NAME}, null, null, null); if (q != null) try { if (q.moveToFirst()) n = q.getString(0); } finally { q.close(); } } catch (RuntimeException e) { /* the name is only for show */ }
        new android.app.AlertDialog.Builder(this).setTitle("Load this update?").setMessage((n == null ? "This file" : n) + "\n\nIts changes are added to your data. Your own edits stay unless the file has a newer version of the same item. Only load a file you asked for.")
            .setNegativeButton("Cancel", null).setPositiveButton("Load", new DialogInterface.OnClickListener() { public void onClick(DialogInterface x, int w) { App.loadFrom(MainActivity.this, u); } }).show();
    }

    /** The reminder opens the app at a page. Anything else in the intent is ignored. */
    private void page(Intent i) { String p = i == null ? null : i.getStringExtra("page"); if (p != null && p.matches("review|add|plan|home|week|payday|shared|entry:[0-9a-f]+")) page = p; }
    @Override protected void onNewIntent(Intent i) { super.onNewIntent(i); page(i); offered(i); }
    @Override public void onRequestPermissionsResult(int rq, String[] p, int[] r) { if (rq == 6) sms(true); refresh(); }

    private void sms(final boolean on) {
        App.change(this, false, new App.Change() { public boolean run(Ledger l) throws JSONException { l.d.getJSONObject("sms").put("off", !on); return true; } });
        Sms.catchUp(this);
    }

    @Override protected void onResume() {
        super.onResume();
        App.onChange = new Runnable() { public void run() { refresh(); } };
        if (allowed()) {
            // Some phones stop the listener when they clean up apps. This asks Android to start it again.
            try { android.service.notification.NotificationListenerService.class.getMethod("requestRebind", ComponentName.class).invoke(null, new ComponentName(this, Listener.class)); }
            catch (Exception e) { /* already running */ }
        }
        final Context c = getApplicationContext();
        // In this order, one after the other, so that the page never waits for them.
        Sms.work.execute(new Runnable() { public void run() { Alerts.warm(c); App.pickUp(c); App.schedule(c); Reminder.set(c); Sms.catchUp(c); } });
        refresh();
    }
    @Override protected void onPause() {
        App.onChange = null; super.onPause(); final Context c = getApplicationContext();
        Sms.work.execute(new Runnable() { public void run() { Alerts.remember(c); } });
    }
    @Override protected void onDestroy() { main.removeCallbacks(show); main.removeCallbacks(uncover); web.destroy(); super.onDestroy(); }

    private final Handler main = new Handler(Looper.getMainLooper());
    private final Runnable show = new Runnable() { public void run() { web.evaluateJavascript("window.poke&&poke()", null); } };
    /** Several changes at once, as when the app opens, redraw the page only once. */
    private void refresh() { main.removeCallbacks(show); main.postDelayed(show, 120); }

    @Override public void onBackPressed() {
        web.evaluateJavascript("window.goBack?goBack():false", new ValueCallback<String>() {
            public void onReceiveValue(String v) { if (!"true".equals(v)) finish(); }
        });
    }

    private boolean allowed() {
        String on = Settings.Secure.getString(getContentResolver(), "enabled_notification_listeners");
        ComponentName me = new ComponentName(this, Listener.class);
        return on != null && (":" + on + ":").contains(":" + me.flattenToString() + ":");
    }

    private void open(final Intent i) { runOnUiThread(new Runnable() { public void run() {
        try { startActivity(i); } catch (ActivityNotFoundException e) { startActivity(new Intent(Settings.ACTION_SETTINGS)); }
    }}); }

    private String receiptFor; private Uri shot;
    private void dropShot() { if (shot != null) try { getContentResolver().delete(shot, null, null); } catch (RuntimeException e) { /* already gone */ } shot = null; }
    @Override protected void onSaveInstanceState(Bundle b) { super.onSaveInstanceState(b); b.putString("receiptFor", receiptFor); b.putParcelable("shot", shot); }
    private void receipt(final Uri u, final boolean camera) {
        final String id = receiptFor; final Uri pic = shot; if (id == null || u == null) return;
        Sms.work.execute(new Runnable() { public void run() {
            boolean ok = false;
            try { Receipts.save(MainActivity.this, id, u); ok = true; } catch (Exception e) { android.util.Log.w("Sorted", "receipt not saved"); }
            final boolean good = ok;
            if (camera) try { getContentResolver().delete(pic, null, null); } catch (RuntimeException e) { /* already gone */ }
            App.change(MainActivity.this, false, new App.Change() { public boolean run(Ledger l) throws JSONException { if (good) l.d.getJSONObject("receipts").put(id, System.currentTimeMillis()); l.d.put("receiptError", good ? "" : id); return true; } });
        }});
    }

    @Override protected void onActivityResult(int rq, int rs, final Intent d) {
        if (rq == 10) { if (rs == RESULT_OK) receipt(shot, true); else dropShot(); shot = null; return; }
        if (rq == 11) { if (rs == RESULT_OK && d != null) receipt(d.getData(), false); return; }
        if (rq == 9 && rs == RESULT_OK && d != null && d.getData() != null) { App.export(this, d.getData(), where(d.getData()), copy); return; }
        if (rq == 8 && rs == RESULT_OK && d != null && d.getData() != null) { App.loadFrom(this, d.getData()); return; }
        final boolean made = rq == 6;
        if (rq != 7 && rq != 6 || rs != RESULT_OK || d == null || d.getData() == null) return;
        final Uri u = d.getData();
        String err = "";
        try { getContentResolver().takePersistableUriPermission(u, Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION); }
        catch (SecurityException e) { err = "That place does not let the app save in the background. Choose another, such as Google Drive."; }
        final String er = err;
        App.change(this, er.isEmpty(), new App.Change() { public boolean run(Ledger l) throws JSONException {
            l.d.put("syncError", er);
            if (er.isEmpty()) { l.d.put("cloud", u.toString()); l.d.put("cloudWhere", where(u)); l.d.remove("synced"); l.d.remove("sending"); l.d.put("made", made); }
            return true;
        }});
    }

    private static String where(Uri u) {
        String a = String.valueOf(u.getAuthority());
        return a.contains("google.android.apps.docs") ? "Google Drive" : a.contains("skydrive") ? "OneDrive" : "this phone";
    }

    private void reminder(final boolean on, final int h, final int m) {
        App.change(this, false, new App.Change() { public boolean run(Ledger l) throws JSONException {
            JSONObject r = l.d.getJSONObject("remind").put("on", on); if (h >= 0) r.put("h", h).put("m", m); return true;
        }});
        Reminder.set(this);
    }

    public final class Bridge {
        @JavascriptInterface public String state() {
                try {
                    JSONObject o, last = Alerts.ready ? null : Alerts.last(MainActivity.this);
                    synchronized (App.class) { o = new JSONObject(App.ledger(MainActivity.this).d.toString()); }
                    // Just after opening, this is what the pages showed last. The page is drawn again when the rest is ready.
                    if (last != null) o.put("dup", last.getJSONObject("dup")).put("upcoming", last.getJSONArray("upcoming"));
                    else { o.put("dup", App.matches(MainActivity.this)); try { o.put("upcoming", Alerts.upcoming(MainActivity.this)); } catch (RuntimeException e) { o.put("upcoming", new JSONArray()); } }
                    o.put("allowed", allowed()); o.put("smsOn", Sms.on(MainActivity.this)); o.put("smsAllowed", Sms.allowed(MainActivity.this)); o.put("notify", Reminder.allowed(MainActivity.this)); o.put("now", System.currentTimeMillis());
                    PowerManager pm = (PowerManager) getSystemService(POWER_SERVICE);
                    o.put("battery", pm.isIgnoringBatteryOptimizations(getPackageName()));
                    return o.toString();
                } catch (JSONException e) { return "{}"; }
        }
        /** The page has drawn the logo itself. */
        @JavascriptInterface public void drawn() { main.post(uncover); }
        /** How far the middle of the screen is from the middle of the page. */
        @JavascriptInterface public float mid() { return mid; }
        /** A light tap under the finger. Android leaves it out when touch feedback is off on the phone. 4 is CLOCK_TICK, 6 is CONTEXT_CLICK. */
        @JavascriptInterface public void tick(final boolean firm) { main.post(new Runnable() { public void run() { web.performHapticFeedback(firm ? 6 : 4); } }); }
        @JavascriptInterface public String history() { return App.history(MainActivity.this); }
        /** Earlier versions of the shared file, by time saved. */
        @JavascriptInterface public String copies() { JSONArray a = new JSONArray(); for (java.io.File f : App.copies(MainActivity.this)) a.put(f.getName()); return a.toString(); }
        @JavascriptInterface public void saveCopy(final String name) { runOnUiThread(new Runnable() { public void run() {
            copy = name == null || name.isEmpty() ? null : name;
            Intent i = new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("application/json")
                .putExtra(Intent.EXTRA_TITLE, "finance-copy-" + new java.text.SimpleDateFormat("yyyy-MM-dd-HHmm", Locale.ROOT).format(copy == null ? new Date() : new Date(Long.parseLong(copy.replace(".gz", "")))) + ".json");
            try { startActivityForResult(i, 9); } catch (ActivityNotFoundException e) { /* no file picker on this phone */ }
        }}); }
        @JavascriptInterface public String apps() {
            JSONArray a = new JSONArray();
            PackageManager pm = getPackageManager();
            Set<String> seen = new HashSet<String>();
            for (ResolveInfo r : pm.queryIntentActivities(new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)) {
                String p = r.activityInfo.packageName;
                if (p.equals(getPackageName()) || !seen.add(p)) continue;
                try { a.put(new JSONObject().put("pkg", p).put("label", String.valueOf(r.activityInfo.applicationInfo.loadLabel(pm)))); } catch (JSONException e) { /* skip */ }
            }
            return a.toString();
        }
        @JavascriptInterface public void source(final String pkg, final String label, final boolean bank, final boolean on) {
            App.change(MainActivity.this, false, new App.Change() { public boolean run(Ledger l) throws JSONException {
                JSONObject s = l.d.getJSONObject("sources");
                if (on) s.put(pkg, new JSONObject().put("label", label).put("bank", bank)); else { s.remove(pkg); l.d.getJSONObject("hidden").remove(pkg); }
                return true;
            }});
        }
        @JavascriptInterface public boolean edit(final String id, final String json, final boolean remember) {
            return App.change(MainActivity.this, true, new App.Change() { public boolean run(Ledger l) throws JSONException { l.edit(id, new JSONObject(json), remember, System.currentTimeMillis()); return true; } }) && edited(id);
        }
        /** Tags the uncategorised payments like this one. Returns how many. */
        @JavascriptInterface public int similar(final String id) { return Alerts.similar(MainActivity.this, id); }
        @JavascriptInterface public void undoSimilar() {
            App.change(MainActivity.this, true, new App.Change() { public boolean run(Ledger l) throws JSONException { Similar.undo(App.hist(MainActivity.this), l, App.matches(MainActivity.this), System.currentTimeMillis(), TimeZone.getDefault()); return true; } });
        }
        @JavascriptInterface public void keepSimilar() { App.change(MainActivity.this, false, new App.Change() { public boolean run(Ledger l) { l.d.remove("auto"); return true; } }); }
        private boolean edited(String id) { Alerts.cancel(MainActivity.this, id); return true; }
        /** The page the reminder asked for, once. */
        @JavascriptInterface public String opening() { String p = page; page = ""; return p; }
        @JavascriptInterface public void sorted(final String id) {
            App.change(MainActivity.this, false, new App.Change() { public boolean run(Ledger l) throws JSONException { l.sorted(id, System.currentTimeMillis()); return true; } });
        }
        /** Bank SMS: asks Android the first time, then switches reading on and off. */
        @JavascriptInterface public void sms(final boolean on) { runOnUiThread(new Runnable() { public void run() {
            if (!on || Sms.allowed(MainActivity.this)) { MainActivity.this.sms(on); return; }
            requestPermissions(new String[]{Sms.READ, Sms.RECEIVE}, 6);
        }}); }
        @JavascriptInterface public boolean bill(final String json) {
            return App.change(MainActivity.this, true, new App.Change() { public boolean run(Ledger l) throws JSONException { Bills.mine(l, new JSONObject(json), System.currentTimeMillis()); return true; } });
        }
        /** Marks one due date as paid, or stops showing a bill the app found by itself. */
        @JavascriptInterface public void billDone(final String key, final String due) {
            App.change(MainActivity.this, false, new App.Change() { public boolean run(Ledger l) throws JSONException {
                if (due == null || due.isEmpty()) l.d.getJSONObject("billsOff").put(key, true); else l.d.getJSONObject("billsPaid").put(key + "|" + due, true); return true;
            }});
        }
        @JavascriptInterface public boolean category(final String name) {
            final String n = name.trim().replaceAll("\\s+", " ");
            return n.length() > 1 && n.length() <= 40 && App.change(MainActivity.this, true, new App.Change() { public boolean run(Ledger l) throws JSONException {
                JSONArray a = l.d.getJSONArray("cats"); for (int i = 0; i < a.length(); i++) if (a.getString(i).equalsIgnoreCase(n)) return true;
                a.put(n); return true;
            }});
        }
        @JavascriptInterface public void option(final String k, final boolean on) {
            if (k.matches("bills|ask|limits|newBill|week|payday|shared")) App.change(MainActivity.this, false, new App.Change() { public boolean run(Ledger l) throws JSONException { l.d.getJSONObject("remind").put(k, on); return true; } });
        }
        /** The order of the sections on Home, and the ones left out. */
        @JavascriptInterface public void home(final String json) {
            App.change(MainActivity.this, false, new App.Change() { public boolean run(Ledger l) throws JSONException { l.d.put("home", new JSONObject(json)); return true; } });
        }
        /** A choice on the planning pages: {"value": …}. */
        @JavascriptInterface public boolean pref(final String id, final String json) {
            return App.change(MainActivity.this, true, new App.Change() { public boolean run(Ledger l) throws JSONException { l.pref(id, new JSONObject(json), System.currentTimeMillis()); return true; } });
        }
        @JavascriptInterface public String receipt(String id) { return Receipts.read(MainActivity.this, id); }
        @JavascriptInterface public void dropReceipt(final String id) {
            App.change(MainActivity.this, false, new App.Change() { public boolean run(Ledger l) throws JSONException { l.d.getJSONObject("receipts").remove(id); return true; } });
            Receipts.remove(MainActivity.this, id);
        }
        /** The camera writes into a picture this app makes in the gallery. It is removed again once the app has its own copy. */
        @JavascriptInterface public void addReceipt(final String id, final boolean camera) { runOnUiThread(new Runnable() { public void run() {
            receiptFor = id; shot = null; Intent i;
            try {
                if (camera) {
                    ContentValues v = new ContentValues(); v.put("_display_name", "receipt-" + System.currentTimeMillis() + ".jpg"); v.put("mime_type", "image/jpeg");
                    shot = getContentResolver().insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, v); if (shot == null) return;
                    i = new Intent(MediaStore.ACTION_IMAGE_CAPTURE).putExtra(MediaStore.EXTRA_OUTPUT, shot).addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    i.setClipData(ClipData.newRawUri("", shot));
                } else i = new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*");
                startActivityForResult(i, camera ? 10 : 11);
            } catch (RuntimeException e) { dropShot(); android.util.Log.w("Sorted", "no camera or picture picker"); }
        }}); }
        @JavascriptInterface public void remind(final boolean on) { reminder(on, -1, 0); }
        @JavascriptInterface public void remindAt() { runOnUiThread(new Runnable() { public void run() {
            int h = 22, m = 0;
            synchronized (App.class) { JSONObject r = App.ledger(MainActivity.this).d.optJSONObject("remind"); h = r.optInt("h", h); m = r.optInt("m", m); }
            new android.app.TimePickerDialog(MainActivity.this, new android.app.TimePickerDialog.OnTimeSetListener() {
                public void onTimeSet(android.widget.TimePicker v, int hour, int minute) { reminder(true, hour, minute); }
            }, h, m, android.text.format.DateFormat.is24HourFormat(MainActivity.this)).show();
        }}); }
        @JavascriptInterface public void remindTest() { try { Reminder.show(MainActivity.this); } catch (Exception e) { android.util.Log.w("Sorted", "reminder not shown"); } }
        /** Android asks once. After a refusal only its settings page can turn notifications on. */
        @JavascriptInterface public void askPost() { runOnUiThread(new Runnable() { public void run() {
            final String post = "android.permission.POST_NOTIFICATIONS"; boolean asked;
            synchronized (App.class) { asked = App.ledger(MainActivity.this).d.optBoolean("askedPost"); }
            if (Build.VERSION.SDK_INT >= 33 && !asked && checkSelfPermission(post) != PackageManager.PERMISSION_GRANTED) {
                App.change(MainActivity.this, false, new App.Change() { public boolean run(Ledger l) throws JSONException { l.d.put("askedPost", true); return true; } });
                requestPermissions(new String[]{post}, 5);
            } else open(new Intent("android.settings.APP_NOTIFICATION_SETTINGS").putExtra("android.provider.extra.APP_PACKAGE", getPackageName()));
        }}); }
        @JavascriptInterface public boolean limit(final String json) {
            return App.change(MainActivity.this, true, new App.Change() { public boolean run(Ledger l) throws JSONException { l.limit(new JSONObject(json), System.currentTimeMillis()); return true; } });
        }
        @JavascriptInterface public boolean add(final String json) {
            return App.change(MainActivity.this, true, new App.Change() { public boolean run(Ledger l) throws JSONException { l.addManual(new JSONObject(json), System.currentTimeMillis()); return true; } });
        }
        /** Matches the phone's own bars to the app's dark or light theme. */
        @JavascriptInterface public void theme(final boolean on) { runOnUiThread(new Runnable() { public void run() {
            if (on != light) {
                light = on; getPreferences(0).edit().putBoolean("light", on).apply(); bars(on);
            }
            // Android 12 and newer draw the opening screen themselves, and can be told which colours to use next time.
            if (Build.VERSION.SDK_INT >= 31) try { Object s = Activity.class.getMethod("getSplashScreen").invoke(MainActivity.this); Class.forName("android.window.SplashScreen").getMethod("setSplashScreenTheme", int.class).invoke(s, on ? R.style.Light : R.style.App); } catch (Exception e) { /* it stays dark */ }
        }}); }
        @JavascriptInterface public void askNotifications() { open(new Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS")); }
        @JavascriptInterface public void appInfo() { open(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", getPackageName(), null))); }
        @JavascriptInterface public void battery() { open(new Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)); }
        @JavascriptInterface public void sync() { App.sync(MainActivity.this, new App.Done() { public void done(boolean ok) { } }); }
        /** The shared file: made new in a folder you pick, or an existing one. */
        @JavascriptInterface public void chooseFile(final boolean make) { runOnUiThread(new Runnable() { public void run() {
            Intent i = new Intent(make ? Intent.ACTION_CREATE_DOCUMENT : Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(make ? "application/json" : "*/*");
            if (make) i.putExtra(Intent.EXTRA_TITLE, "finance.json");
            i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
            try { startActivityForResult(i, make ? 6 : 7); } catch (ActivityNotFoundException e) { /* no file picker on this phone */ }
        }}); }
        /** A version with changes made elsewhere, to add to the shared file. */
        @JavascriptInterface public void loadChanges() { runOnUiThread(new Runnable() { public void run() {
            try { startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), 8); } catch (ActivityNotFoundException e) { /* no file picker on this phone */ }
        }}); }
    }
}
