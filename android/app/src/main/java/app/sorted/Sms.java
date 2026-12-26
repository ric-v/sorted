package app.sorted;

import android.content.*;
import android.content.pm.PackageManager;
import android.os.*;
import android.telephony.SmsMessage;
import java.util.*;

/** Hears new SMS. Dart is told the sender first, and gets the text only when that is a bank. */
public class Sms extends BroadcastReceiver {
    static final String READ = "android.permission.READ_SMS", RECEIVE = "android.permission.RECEIVE_SMS";
    static boolean allowed(Context c) { return c.checkSelfPermission(READ) == PackageManager.PERMISSION_GRANTED && c.checkSelfPermission(RECEIVE) == PackageManager.PERMISSION_GRANTED; }

    /** Tells Android once that a broadcast is dealt with. It does not wait longer than 10 seconds, and a missed SMS is read from the inbox later. */
    static Runnable finish(final BroadcastReceiver.PendingResult p) {
        final Runnable r = new Runnable() { boolean done; public void run() { if (!done) { done = true; p.finish(); } } };
        new Handler(Looper.getMainLooper()).postDelayed(r, 9000);
        return r;
    }

    @Override public void onReceive(final Context c, Intent i) {
        if (!"android.provider.Telephony.SMS_RECEIVED".equals(i.getAction()) || !allowed(c)) return;
        final SmsMessage[] parts = android.provider.Telephony.Sms.Intents.getMessagesFromIntent(i);
        if (parts == null || parts.length == 0 || parts[0] == null) return;
        final String from = parts[0].getDisplayOriginatingAddress(); final long now = System.currentTimeMillis();
        // Banks write under a name. A message from a phone number needs no look at all.
        if (from == null || !from.matches(".*[A-Za-z].*")) return;
        final Runnable done = finish(goAsync());
        Engine.ask(c, "isBank", Collections.singletonList(from), new Engine.Done() { public void done(Object yes) {
            if (!Boolean.TRUE.equals(yes)) { done.run(); return; }
            StringBuilder b = new StringBuilder(); for (SmsMessage m : parts) if (m != null && m.getDisplayMessageBody() != null) b.append(m.getDisplayMessageBody());
            Engine.ask(c, "alert", Arrays.<Object>asList("sms", from, b.toString(), now), new Engine.Done() { public void done(Object x) { done.run(); } });
        }});
    }
}
