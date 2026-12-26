package app.sorted;

import android.app.Notification;
import android.content.*;
import android.os.*;
import android.service.notification.*;
import java.util.*;

/** Hears the notifications of the apps you switched on, and hands them to Dart. */
public class Listener extends NotificationListenerService {
    /** The apps to read. Kept here as well, so that no other app's notification goes any further. */
    static void watch(Context c, List<String> pkgs) { Phone.prefs(c).edit().putStringSet("watch", new HashSet<String>(pkgs)).apply(); }
    private static Set<String> watched(Context c) { return Phone.prefs(c).getStringSet("watch", null); }

    @Override public void onListenerConnected() {
        // Dart reads the SMS that came while the app was stopped, and says which apps to read.
        Engine.ask(this, "wake", null, new Engine.Done() { public void done(Object x) {
            // Picks up alerts that arrived meanwhile and are still showing.
            try { StatusBarNotification[] a = getActiveNotifications(); if (a != null) for (StatusBarNotification s : a) handle(s); }
            catch (RuntimeException e) { /* Android can refuse this just after a restart; new alerts still arrive */ }
        }});
    }

    @Override public void onNotificationPosted(StatusBarNotification s) { handle(s); }

    private void handle(StatusBarNotification s) {
        String pkg = s.getPackageName(); Set<String> w = watched(this);
        // Apps that were not switched on are never read. Before Dart has run once, onListenerConnected comes back to it.
        if (w == null || !w.contains(pkg)) return;
        try { read(pkg, s); } catch (RuntimeException e) { android.util.Log.w("Sorted", "an alert could not be read"); }
    }

    private void read(String pkg, StatusBarNotification s) {
        Notification n = s.getNotification(); Bundle x = n.extras;
        if (x == null) return;
        String title = str(x, "android.title");
        long when = n.when > 0 && Math.abs(n.when - s.getPostTime()) < 86400000L ? n.when : s.getPostTime();
        Parcelable[] msgs = x.getParcelableArray("android.messages");
        if (msgs != null && msgs.length > 0) {
            for (Parcelable m : msgs) if (m instanceof Bundle) one(pkg, title, str((Bundle) m, "text"), ((Bundle) m).getLong("time", when));
            return;
        }
        if ((n.flags & Notification.FLAG_GROUP_SUMMARY) != 0) return;
        String big = str(x, "android.bigText"), text = str(x, "android.text");
        one(pkg, title, big.length() >= text.length() ? big : text, when);
    }
    private static String str(Bundle b, String k) { CharSequence c = b.getCharSequence(k); return c == null ? "" : c.toString(); }
    private void one(String pkg, String title, String body, long when) { if (!body.isEmpty() || !title.isEmpty()) Engine.ask(this, "alert", Arrays.<Object>asList(pkg, title, body, when), null); }
}
