package app.sorted;

import android.app.*;
import android.content.*;
import android.util.Log;
import java.util.*;
import org.json.*;

/** The daily reminder to add missing payments and sort the day's loose ones. Android forgets alarms on a restart or an update, so it is set again after those too. */
public class Reminder extends BroadcastReceiver {
    private static final String FIRE = "app.sorted.REMIND", BILLS = "app.sorted.BILLS", CHANNEL = "daily";

    @Override public void onReceive(Context c, Intent i) {
        if (FIRE.equals(i.getAction())) try { if (settings(c).getBoolean("on")) show(c); } catch (Exception e) { Log.w("Sorted", "reminder not shown"); }
        if (BILLS.equals(i.getAction())) Alerts.morning(c);
        if (Alerts.TAG.equals(i.getAction())) { Alerts.tag(c, i.getStringExtra("id"), i.getStringExtra("cat")); return; }
        set(c); Sms.catchUp(c);
    }

    private static String done = "";
    private static JSONObject settings(Context c) throws JSONException { synchronized (App.class) { return new JSONObject(App.ledger(c).d.getJSONObject("remind").toString()); } }

    /** Sets the next reminder, or clears it when it is off. Safe to call at any time. */
    static synchronized void set(Context c) {
        // Opening the app asks for this several times in a row. The same times need no second setting.
        String want; try { JSONObject s = settings(c); want = Ledger.next(System.currentTimeMillis(), 9, 0, TimeZone.getDefault()) + "|" + (s.getBoolean("on") ? Ledger.next(System.currentTimeMillis(), s.getInt("h"), s.getInt("m"), TimeZone.getDefault()) : 0); } catch (JSONException e) { want = ""; }
        if (!want.isEmpty() && want.equals(done)) return;
        done = want;
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        // Bills are named in the morning, while there is time to pay them.
        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, Ledger.next(System.currentTimeMillis(), 9, 0, TimeZone.getDefault()), PendingIntent.getBroadcast(c, 4, new Intent(c, Reminder.class).setAction(BILLS), PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        PendingIntent p = PendingIntent.getBroadcast(c, 1, new Intent(c, Reminder.class).setAction(FIRE), PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        try {
            JSONObject s = settings(c);
            if (!s.getBoolean("on")) { am.cancel(p); return; }
            long at = Ledger.next(System.currentTimeMillis(), s.getInt("h"), s.getInt("m"), TimeZone.getDefault());
            try { am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, p); }
            catch (SecurityException e) { am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, p); }
        } catch (JSONException e) { Log.w("Sorted", "reminder not set"); }
    }

    /** True when Android lets this app show notifications. The method is newer than the SDK this is built with. */
    static boolean allowed(Context c) {
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        try { return (Boolean) NotificationManager.class.getMethod("areNotificationsEnabled").invoke(nm); } catch (Exception e) { return true; }
    }

    static PendingIntent open(Context c, int code, String page) {
        return PendingIntent.getActivity(c, code, new Intent(c, MainActivity.class).putExtra("page", page).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    static void show(Context c) throws Exception {
        long[] d; synchronized (App.class) { d = App.ledger(c).day(System.currentTimeMillis(), TimeZone.getDefault()); }
        String title = d[1] == 0 ? "Anything missing from today?" : d[1] == 1 ? "1 payment to sort today" : d[1] + " payments to sort today";
        String text = (d[0] == 0 ? "Nothing spent today." : "\u20b9" + java.text.NumberFormat.getIntegerInstance(new Locale("en", "IN")).format(Math.round(d[0] / 100.0)) + " today.") + " Tap to finish the day.";
        NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
        // Amounts stay off the lock screen when the phone hides private notifications.
        Notification plain = builder(c, CHANNEL, "Daily reminder").setContentTitle("Time to check today's payments").build();
        nm.notify(1, builder(c, CHANNEL, "Daily reminder").setContentTitle(title).setContentText(text).setStyle(new Notification.BigTextStyle().bigText(text)).setContentIntent(open(c, 2, "review")).setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE).setPublicVersion(plain)
            .addAction(new Notification.Action.Builder((android.graphics.drawable.Icon) null, "Add a payment", open(c, 3, "add")).build()).build());
    }
    static Notification.Builder builder(Context c, String channel, String name) throws Exception {
        // Channels came with Android 8, after the SDK this is built with.
        Class<?> ch = Class.forName("android.app.NotificationChannel");
        NotificationManager.class.getMethod("createNotificationChannel", ch).invoke(c.getSystemService(Context.NOTIFICATION_SERVICE), ch.getConstructor(String.class, CharSequence.class, int.class).newInstance(channel, name, 3));
        Notification.Builder b = new Notification.Builder(c).setSmallIcon(R.drawable.note).setColor(0xFF7AA3DC);
        Notification.Builder.class.getMethod("setChannelId", String.class).invoke(b, channel);
        return b;
    }
}
