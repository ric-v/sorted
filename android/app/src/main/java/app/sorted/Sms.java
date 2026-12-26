package app.sorted;

import android.content.*;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.net.Uri;
import android.telephony.SmsMessage;
import android.util.Log;
import java.util.*;
import java.util.concurrent.*;
import org.json.*;

/** Reads bank SMS. The sender is looked at first, and the text of a message is only opened when the sender is a bank. */
public class Sms extends BroadcastReceiver {
    static final String READ = "android.permission.READ_SMS", RECEIVE = "android.permission.RECEIVE_SMS";
    static final ExecutorService work = Executors.newSingleThreadExecutor();
    private static final long DAY = 86400000L;

    static boolean allowed(Context c) { return c.checkSelfPermission(READ) == PackageManager.PERMISSION_GRANTED && c.checkSelfPermission(RECEIVE) == PackageManager.PERMISSION_GRANTED; }
    static boolean on(Context c) { synchronized (App.class) { return allowed(c) && !App.ledger(c).d.optJSONObject("sms").optBoolean("off"); } }

    @Override public void onReceive(Context ctx, Intent i) {
        final Context c = ctx.getApplicationContext();
        if (!"android.provider.Telephony.SMS_RECEIVED".equals(i.getAction()) || !allowed(c)) return;
        SmsMessage[] parts = android.provider.Telephony.Sms.Intents.getMessagesFromIntent(i);
        if (parts == null || parts.length == 0 || parts[0] == null) return;
        final String from = parts[0].getDisplayOriginatingAddress();
        if (!Parser.bankSender(from)) return;
        final StringBuilder b = new StringBuilder(); for (SmsMessage m : parts) if (m != null && m.getDisplayMessageBody() != null) b.append(m.getDisplayMessageBody());
        final PendingResult done = goAsync(); final long now = System.currentTimeMillis();
        work.execute(new Runnable() { public void run() {
            try { if (on(c)) Alerts.take(c, "sms", false, "SMS", from, b.toString(), now); } catch (RuntimeException e) { Log.w("Sorted", "an SMS could not be read"); } finally { done.finish(); }
        }});
    }

    private static final class Msg { long id, at; String from, body; }

    /** Reads bank SMS that came since the last look. The first time it goes back to the end of the statements, at most 120 days. */
    static void catchUp(final Context ctx) {
        final Context c = ctx.getApplicationContext();
        if (!on(c)) return;
        work.execute(new Runnable() { public void run() {
            try { scan(c); } catch (Exception e) { Log.w("Sorted", "the SMS inbox could not be read"); }
        }});
    }

    private static void scan(Context c) throws Exception {
        final long now = System.currentTimeMillis(), upto; final JSONObject through; final TimeZone tz = TimeZone.getDefault();
        synchronized (App.class) {
            upto = App.ledger(c).d.getJSONObject("sms").optLong("upto");
            JSONObject h = App.hist(c), t = h == null ? null : h.optJSONObject("through");
            if (upto == 0 && t == null) return; // Past messages wait for the statements, or they would show twice.
            through = t == null ? new JSONObject() : t;
        }
        long from = upto - 10 * 60000L;
        if (upto == 0) {
            from = now - 30 * DAY;
            for (Iterator<String> i = through.keys(); i.hasNext();) from = Math.min(from, (Portable.utc(through.getString(i.next())) - 1) * DAY);
            from = Math.max(from, now - 120 * DAY);
        }
        final List<Msg> ms = new ArrayList<Msg>(); Uri inbox = Uri.parse("content://sms/inbox"); ContentResolver r = c.getContentResolver();
        Cursor q = r.query(inbox, new String[]{"_id", "address", "date"}, "date > ?", new String[]{String.valueOf(from)}, "date ASC");
        if (q == null) return;
        try { while (q.moveToNext()) if (Parser.bankSender(q.getString(1))) { Msg m = new Msg(); m.id = q.getLong(0); m.from = q.getString(1); m.at = q.getLong(2); ms.add(m); } } finally { q.close(); }
        for (Msg m : ms) {
            q = r.query(inbox, new String[]{"body"}, "_id = ?", new String[]{String.valueOf(m.id)}, null);
            if (q == null) return;
            try { m.body = q.moveToFirst() ? q.getString(0) : null; } finally { q.close(); }
        }
        if (ms.isEmpty() && upto != 0) { App.quiet(c, new App.Change() { public boolean run(Ledger l) throws JSONException { l.d.getJSONObject("sms").put("upto", now); return true; } }); return; }
        final int[] got = {0};
        App.change(c, false, new App.Change() { public boolean run(Ledger l) throws JSONException {
            int all = 0;
            for (Msg m : ms) {
                if (m.body == null) continue;
                int k = Intake.into(l, "sms", false, "SMS", m.from, m.body, m.at, tz, through);
                if (k != Intake.NONE) got[0]++;
                if (k == Intake.PAYMENT) all++;
            }
            JSONObject s = l.d.getJSONObject("sms");
            if (upto == 0) s.put("found", all).put("since", ms.isEmpty() ? now : ms.get(0).at);
            s.put("upto", now); if (got[0] > 0) l.d.put("pending", true);
            return true;
        }});
        if (got[0] > 0) App.schedule(c);
        Alerts.newBills(c);
    }
}
