package app.sorted;

import android.app.Notification;
import android.os.*;
import android.service.notification.*;
import org.json.*;

public class Listener extends NotificationListenerService {
    private static final java.util.concurrent.ExecutorService work = java.util.concurrent.Executors.newSingleThreadExecutor();

    @Override public void onListenerConnected() {
        Reminder.set(this); Sms.catchUp(this);
        // Picks up alerts that arrived while the listener was stopped and are still showing.
        try {
            StatusBarNotification[] a = getActiveNotifications();
            if (a != null) for (StatusBarNotification s : a) handle(s);
        } catch (RuntimeException e) { /* Android can refuse this just after a restart; new alerts still arrive */ }
    }

    @Override public void onNotificationPosted(StatusBarNotification s) { handle(s); }

    private void handle(final StatusBarNotification s) {
        final String pkg = s.getPackageName();
        // Apps that were not switched on are never read.
        synchronized (App.class) { if (!App.ledger(this).watches(pkg)) return; }
        work.execute(new Runnable() { public void run() {
            try { read(pkg, s); } catch (RuntimeException e) { android.util.Log.w("Sorted", "an alert could not be read"); }
        }});
    }

    private void read(String pkg, StatusBarNotification s) {
        Notification n = s.getNotification();
        Bundle x = n.extras;
        if (x == null) return;
        String title = str(x, "android.title");
        long when = n.when > 0 && Math.abs(n.when - s.getPostTime()) < 86400000L ? n.when : s.getPostTime();
        Parcelable[] msgs = x.getParcelableArray("android.messages");
        if (msgs != null && msgs.length > 0) {
            for (Parcelable m : msgs) if (m instanceof Bundle) {
                Bundle b = (Bundle) m;
                CharSequence t = b.getCharSequence("text");
                if (t != null) one(pkg, title, t.toString(), b.getLong("time", when));
            }
            return;
        }
        if ((n.flags & Notification.FLAG_GROUP_SUMMARY) != 0) return;
        String big = str(x, "android.bigText"), text = str(x, "android.text");
        one(pkg, title, big.length() >= text.length() ? big : text, when);
    }

    private static String str(Bundle b, String k) { CharSequence c = b.getCharSequence(k); return c == null ? "" : c.toString(); }

    private void one(final String pkg, final String title, final String body, final long when) {
        if (body.isEmpty() && title.isEmpty()) return;
        final boolean hidden = body.toLowerCase(java.util.Locale.ROOT).contains("sensitive notification content hidden");
        final JSONObject src;
        synchronized (App.class) { src = App.ledger(this).d.optJSONObject("sources").optJSONObject(pkg); }
        if (src == null) return;
        if (!hidden) { Alerts.take(this, pkg, src.optBoolean("bank"), src.optString("label"), title, body, when); return; }
        App.change(this, false, new App.Change() { public boolean run(Ledger l) throws JSONException {
            JSONObject st = l.d.getJSONObject("stats");
            st.put("last", System.currentTimeMillis());
            l.d.getJSONObject("hidden").put(pkg, l.d.getJSONObject("hidden").optInt(pkg) + 1); return true;
        }});
    }
}
