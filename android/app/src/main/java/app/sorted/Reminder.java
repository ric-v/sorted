package app.sorted;

import android.app.*;
import android.content.*;
import java.util.*;

/** Wakes Dart for the evening reminder, the morning note and the buttons on a notification. Android forgets alarms on a restart or an update, so Dart sets them again after those too. */
public class Reminder extends BroadcastReceiver {
    static final String TAG = "app.sorted.TAG", METER = "app.sorted.METER", KM = "km";
    private static final String FIRE = "app.sorted.REMIND", BILLS = "app.sorted.BILLS";

    @Override public void onReceive(Context c, Intent i) {
        String a = i.getAction(), what = FIRE.equals(a) ? "evening" : BILLS.equals(a) ? "morning" : TAG.equals(a) ? "tag" : METER.equals(a) ? "meter" : "wake";
        final Runnable done = Sms.finish(goAsync());
        if (Stay.came(c.getApplicationContext(), i, done)) return;
        if (what.equals("morning") || what.equals("wake")) Stay.back(c);
        Engine.ask(c, what, what.equals("tag") ? Arrays.asList(i.getStringExtra("id"), i.getStringExtra("cat")) : what.equals("meter") ? Arrays.asList(i.getStringExtra("id"), i.getStringExtra("does"), typed(i)) : null, new Engine.Done() { public void done(Object x) { done.run(); } });
    }

    private static String typed(Intent i) { android.os.Bundle b = RemoteInput.getResultsFromIntent(i); CharSequence t = b == null ? null : b.getCharSequence(KM); return t == null ? "" : t.toString(); }

    /** A button on the question about the meter. With a hint, something is typed into it. */
    static Notification.Action meter(Context c, String label, String id, String does, String hint) {
        Intent i = new Intent(c, Reminder.class).setAction(METER).setData(android.net.Uri.fromParts("meter", id, does)).putExtra("id", id).putExtra("does", does);
        boolean fills = hint != null, new_ = android.os.Build.VERSION.SDK_INT >= 31;
        PendingIntent p = PendingIntent.getBroadcast(c, 0, i, PendingIntent.FLAG_UPDATE_CURRENT | (!fills ? PendingIntent.FLAG_IMMUTABLE : new_ ? PendingIntent.FLAG_MUTABLE : 0));
        Notification.Action.Builder b = new Notification.Action.Builder((android.graphics.drawable.Icon) null, label, p);
        if (fills) b.addRemoteInput(new RemoteInput.Builder(KM).setLabel(hint).build());
        // Nobody else should change anything on a locked phone.
        if (new_) b.setAuthenticationRequired(true);
        return b.build();
    }

    /** Sets both times, which Android may move by some minutes. The evening one is cleared when it is 0. */
    static void set(Context c, long morning, long evening) {
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, morning, alarm(c, 4, BILLS));
        PendingIntent p = alarm(c, 1, FIRE);
        if (evening == 0) { am.cancel(p); return; }
        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, evening, p);
    }
    private static PendingIntent alarm(Context c, int code, String action) { return PendingIntent.getBroadcast(c, code, new Intent(c, Reminder.class).setAction(action), PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE); }
}
