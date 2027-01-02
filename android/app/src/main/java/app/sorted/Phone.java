package app.sorted;

import android.app.*;
import android.app.job.*;
import android.content.*;
import android.content.pm.*;
import android.database.Cursor;
import android.net.*;
import android.os.*;
import android.provider.Settings;
import java.io.*;
import java.util.*;

/** What Dart can ask of the phone. The names are the ones used in lib/device/android_device.dart. */
final class Phone {
    /** An answer that Dart tells apart from other failures. */
    static final class Refused extends Exception { Refused(String why) { super(why); } }

    private final Context c;
    Phone(Context c) { this.c = c; }

    Object call(String name, List<?> a) throws Exception {
        switch (name) {
            case "ready": Engine.ready(); return null;
            case "places": return Arrays.asList(c.getFilesDir().getPath(), c.getExternalFilesDir(null) == null ? "" : c.getExternalFilesDir(null).getPath());
            case "rights": return rights();
            case "watch": Listener.watch(c, texts(a)); return null;
            case "notify": show((Map<?, ?>) a.get(0)); return null;
            case "cancel": manager(c).cancel(text(a, 0), 1); return null;
            case "alarms": Reminder.set(c, number(a, 0), number(a, 1)); return null;
            case "schedule": schedule(); return null;
            case "weekly": weekly(yes(a, 0)); return null;
            case "smsList": return smsList(number(a, 0));
            case "smsBody": return smsBody(number(a, 0));
            case "readFile": return readFile(Uri.parse(text(a, 0)), yes(a, 1));
            case "writeFile": writeFile(Uri.parse(text(a, 0)), (byte[]) a.get(1), yes(a, 2)); return null;
            case "apps": return apps(new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER));
            // Apps that can pay by UPI. They are only opened: no payment is handed to them.
            case "upiApps": return apps(new Intent(Intent.ACTION_VIEW, Uri.parse("upi://pay")));
            case "shareText": return shareText(text(a, 0));
            case "openWeb": return openWeb(text(a, 0));
            case "dial": return dial(text(a, 0));
            case "openApp": return openApp(text(a, 0));
            case "letters": return Letters.read((byte[]) a.get(0), (int) number(a, 1), (int) number(a, 2));
            case "receipt": return Receipts.read(c, text(a, 0));
            case "dropReceipt": Receipts.remove(c, text(a, 0)); return null;
            case "page": return Receipts.page(c, (byte[]) a.get(0));
            case "hasWidget": return !Widget.present(c).isEmpty();
            case "widget": Glance.keep(c, text(a, 0)); Widget.drawAll(c); Stay.draw(c); return null;
            case "stay": Stay.back(c); return null;
            case "note": return note(text(a, 0));
            case "setNote": prefs(c).edit().putString("note." + text(a, 0), text(a, 1)).apply(); return null;
        }
        MainActivity s = Engine.screen;
        if (s == null) { if (MainActivity.ASKS.contains(name)) return null; throw new NoSuchMethodException(name); }
        return s.call(name, a);
    }
    static String text(List<?> a, int i) { return a.size() > i && a.get(i) != null ? String.valueOf(a.get(i)) : ""; }
    static boolean yes(List<?> a, int i) { return a.size() > i && Boolean.TRUE.equals(a.get(i)); }
    static long number(List<?> a, int i) { return a.size() > i && a.get(i) instanceof Number ? ((Number) a.get(i)).longValue() : 0; }
    private static List<String> texts(List<?> a) { List<String> l = new ArrayList<String>(); for (Object o : a) l.add(String.valueOf(o)); return l; }
    /** The settings file has the name the first versions gave it. */
    static SharedPreferences prefs(Context c) { return c.getSharedPreferences("MainActivity", 0); }

    /** Whether the opening screen is light: as chosen, or as the phone is. */
    static boolean light(Context c) {
        if (!follows(c)) return "light".equals(prefs(c).getString("note.mode", "light"));
        return (c.getResources().getConfiguration().uiMode & android.content.res.Configuration.UI_MODE_NIGHT_MASK) != android.content.res.Configuration.UI_MODE_NIGHT_YES;
    }

    static boolean follows(Context c) { String v = prefs(c).getString("note.mode", null); return v == null ? !prefs(c).getBoolean("light", false) : v.equals("phone"); }

    /** Small things the screens keep. Before there was a note about the look, only the opening screen knew it. */
    private String note(String k) { String v = prefs(c).getString("note." + k, null); return v == null && k.equals("mode") && prefs(c).getBoolean("light", false) ? "light" : v; }

    private Map<String, Object> rights() {
        Map<String, Object> m = new HashMap<String, Object>();
        String on = Settings.Secure.getString(c.getContentResolver(), "enabled_notification_listeners");
        m.put("allowed", on != null && (":" + on + ":").contains(":" + new ComponentName(c, Listener.class).flattenToString() + ":"));
        m.put("maker", Build.MANUFACTURER);
        m.put("canTile", Build.VERSION.SDK_INT >= 33);
        m.put("canWidget", android.appwidget.AppWidgetManager.getInstance(c).isRequestPinAppWidgetSupported());
        m.put("widgets", Widget.present(c));
        m.put("smsAllowed", Sms.allowed(c));
        m.put("notify", manager(c).areNotificationsEnabled());
        m.put("battery", ((PowerManager) c.getSystemService(Context.POWER_SERVICE)).isIgnoringBatteryOptimizations(c.getPackageName()));
        return m;
    }

    // ---- Notifications ----
    static NotificationManager manager(Context c) { return (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE); }
    private Notification.Builder builder(String channel, String name) {
        manager(c).createNotificationChannel(new NotificationChannel(channel, name, NotificationManager.IMPORTANCE_DEFAULT));
        return new Notification.Builder(c, channel).setSmallIcon(R.drawable.note).setColor(0xFF7AA3DC);
    }
    private static String get(Map<?, ?> m, String k) { return m.get(k) == null ? "" : String.valueOf(m.get(k)); }
    /** With a [tag], the notification of that name goes away: Android does that by itself only for a tap on the text. */
    private PendingIntent open(int code, String page, String tag) {
        return PendingIntent.getActivity(c, code, new Intent(c, MainActivity.class).putExtra("page", page).putExtra("tag", tag).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }
    private void show(Map<?, ?> m) {
        String channel = get(m, "channel"), name = get(m, "name"), tag = get(m, "tag"), page = get(m, "page");
        Notification.Builder b = builder(channel, name).setContentTitle(get(m, "title")).setContentText(get(m, "text")).setContentIntent(open(tag.hashCode(), page, null)).setAutoCancel(true).setOnlyAlertOnce(Boolean.TRUE.equals(m.get("once")))
            // Amounts stay off the lock screen when the phone hides private notifications.
            .setVisibility(Notification.VISIBILITY_PRIVATE).setPublicVersion(builder(channel, name).setContentTitle(get(m, "plain")).build());
        if (m.get("lines") instanceof List) { Notification.InboxStyle s = new Notification.InboxStyle(); for (Object x : (List<?>) m.get("lines")) s.addLine(String.valueOf(x)); b.setStyle(s); }
        else b.setStyle(new Notification.BigTextStyle().bigText(get(m, "text")));
        if (m.get("buttons") instanceof List) for (Object x : (List<?>) m.get("buttons")) {
            Map<?, ?> t = (Map<?, ?>) x; PendingIntent p;
            if (t.get("does") != null) { b.addAction(Reminder.meter(c, get(t, "label"), get(t, "id"), get(t, "does"), t.get("hint") == null ? null : get(t, "hint"))); continue; }
            if (t.get("page") != null) p = open((tag + "|" + get(t, "page")).hashCode(), get(t, "page"), tag);
            else p = PendingIntent.getBroadcast(c, 0, new Intent(c, Reminder.class).setAction(Reminder.TAG).setData(Uri.fromParts("tag", get(t, "id"), get(t, "category"))).putExtra("id", get(t, "id")).putExtra("cat", get(t, "category")), PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
            b.addAction(new Notification.Action.Builder((android.graphics.drawable.Icon) null, get(t, "label"), p).build());
        }
        manager(c).notify(tag, 1, b.build());
    }

    // ---- Saving to the shared file ----
    /** A job survives the app being closed, waits for a connection, and Android retries it if the save fails. */
    private void schedule() {
        JobScheduler js = (JobScheduler) c.getSystemService(Context.JOB_SCHEDULER_SERVICE); ComponentName n = new ComponentName(c, SyncJob.class);
        js.schedule(new JobInfo.Builder(1, n).setMinimumLatency(3000).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setBackoffCriteria(60000, JobInfo.BACKOFF_POLICY_EXPONENTIAL).setPersisted(true).build());
        // Brings in changes made by others while no payment comes in.
        if (js.getPendingJob(2) == null) js.schedule(new JobInfo.Builder(2, n).setPeriodic(3 * 3600000L).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setPersisted(true).build());
    }
    /** The backup, once in seven days, while the phone charges. */
    private void weekly(boolean on) {
        JobScheduler js = (JobScheduler) c.getSystemService(Context.JOB_SCHEDULER_SERVICE);
        if (on) js.schedule(new JobInfo.Builder(3, new ComponentName(c, SyncJob.class)).setPeriodic(7 * 86400000L).setRequiresCharging(true).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setPersisted(true).build());
        else js.cancel(3);
    }
    private void connected(boolean needed) throws Refused {
        if (!needed) return;
        NetworkInfo net = ((ConnectivityManager) c.getSystemService(Context.CONNECTIVITY_SERVICE)).getActiveNetworkInfo();
        if (net == null || !net.isConnected()) throw new Refused("offline");
    }
    /** @param online refuses while offline: a cloud app may then show an old version, and saving on top of that would undo newer changes. */
    private byte[] readFile(Uri u, boolean online) throws Exception {
        connected(online);
        try {
            InputStream i = c.getContentResolver().openInputStream(u); if (i == null) throw new IOException("closed");
            ByteArrayOutputStream b = new ByteArrayOutputStream(); byte[] buf = new byte[16384]; int k;
            try { while ((k = i.read(buf)) > 0) { b.write(buf, 0, k); if (b.size() > 170000000) throw new IOException("too large"); } } finally { i.close(); }
            return b.toByteArray();
        } catch (SecurityException e) { throw new Refused("access"); }
    }
    private void writeFile(Uri u, byte[] data, boolean online) throws Exception {
        connected(online);
        try {
            OutputStream o = c.getContentResolver().openOutputStream(u, "wt"); if (o == null) throw new IOException("closed");
            try { o.write(data); } finally { o.close(); }
        } catch (SecurityException e) { throw new Refused("access"); }
        if (!Arrays.equals(readFile(u, false), data)) throw new IOException("differs");
    }

    // ---- Bank SMS. Dart sees who sent a message first, and asks for the text only when that is a bank. ----
    private static final Uri INBOX = Uri.parse("content://sms/inbox");
    private List<Object> smsList(long from) {
        List<Object> out = new ArrayList<Object>(); if (!Sms.allowed(c)) return out;
        Cursor q = c.getContentResolver().query(INBOX, new String[]{"_id", "address", "date"}, "date > ?", new String[]{String.valueOf(from)}, "date ASC");
        if (q == null) return null;
        try { while (q.moveToNext()) out.add(Arrays.<Object>asList(q.getLong(0), q.getString(1), q.getLong(2))); } finally { q.close(); }
        return out;
    }
    private String smsBody(long id) {
        Cursor q = c.getContentResolver().query(INBOX, new String[]{"body"}, "_id = ?", new String[]{String.valueOf(id)}, null);
        if (q == null) return null;
        try { return q.moveToFirst() ? q.getString(0) : null; } finally { q.close(); }
    }

    /** The apps with an icon on this phone, to choose from. */
    private boolean openApp(String app) {
        Intent i = c.getPackageManager().getLaunchIntentForPackage(app);
        if (i == null) return false;
        try { c.startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); return true; } catch (RuntimeException e) { return false; }
    }
    /** Puts a number into the phone app. You press the call button there. */
    private boolean dial(String n) {
        if (!n.matches("\\+?[0-9]{3,15}")) return false;
        try { c.startActivity(new Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", n, null)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); return true; } catch (RuntimeException e) { return false; }
    }
    /** Opens a page in the browser. */
    private boolean openWeb(String at) {
        if (!at.startsWith("https://github.com/") && !at.startsWith("https://www.incometax.gov.in/") && !at.startsWith("https://parivahan.gov.in/")) return false;
        try { c.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(at)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); return true; } catch (RuntimeException e) { return false; }
    }
    /** Lets you choose an app to send a message with. */
    private boolean shareText(String s) {
        Intent i = new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, s);
        try { c.startActivity(Intent.createChooser(i, null).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); return true; } catch (RuntimeException e) { return false; }
    }
    private List<Object> apps(Intent which) {
        List<Object> out = new ArrayList<Object>(); PackageManager pm = c.getPackageManager(); Set<String> seen = new HashSet<String>();
        for (ResolveInfo r : pm.queryIntentActivities(which, 0)) {
            String p = r.activityInfo.packageName;
            if (!p.equals(c.getPackageName()) && seen.add(p)) out.add(Arrays.asList(p, String.valueOf(r.activityInfo.applicationInfo.loadLabel(pm))));
        }
        return out;
    }
}
