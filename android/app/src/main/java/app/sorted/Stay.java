package app.sorted;

import android.app.*;
import android.content.*;
import android.net.Uri;
import android.os.*;
import android.view.View;
import android.widget.RemoteViews;
import java.util.*;
import org.json.*;

/** The quiet notification that stays, with its buttons. A payment can be typed into it. */
final class Stay {
    static final String TYPED = "app.sorted.TYPED", UNDO = "app.sorted.UNDO", GONE = "app.sorted.GONE", AGAIN = "app.sorted.AGAIN", WORDS = "words";
    private static final String TAG = "stay", CHANNEL = "stay";
    /** How long the answer to what was typed shows. */
    private static final long SAID = 120000;
    private Stay() {}

    private static SharedPreferences prefs(Context c) { return Phone.prefs(c); }

    /** Shows it as Dart last said, or takes it away when it is switched off. */
    static void draw(Context c) {
        Glance g = Glance.of(c); JSONObject s = g.all.optJSONObject("stay"); NotificationManager m = Phone.manager(c);
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE); PendingIntent again = send(c, AGAIN, "", false);
        if (s == null) { m.cancel(TAG, 1); am.cancel(again); return; }
        if (prefs(c).getBoolean("stay.gone", false)) return;
        long now = System.currentTimeMillis(), until = prefs(c).getLong("stay.until", 0); boolean said = until > now && until <= now + SAID;
        // The next day has other figures, and an answer makes room again. Neither has to be on the minute.
        Calendar d = Calendar.getInstance(); d.add(Calendar.DATE, 1); d.set(Calendar.HOUR_OF_DAY, 0); d.set(Calendar.MINUTE, 0); d.set(Calendar.SECOND, 1);
        am.set(AlarmManager.RTC, said ? until : d.getTimeInMillis(), again);

        NotificationChannel ch = new NotificationChannel(CHANNEL, g.word("channel"), NotificationManager.IMPORTANCE_DEFAULT);
        ch.setSound(null, null); ch.enableVibration(false); ch.enableLights(false); ch.setShowBadge(false); m.createNotificationChannel(ch);
        JSONObject x = Glance.today(s.optJSONArray("days")); if (x == null) x = new JSONObject();
        Notification.Builder b = base(c).setContentIntent(Widget.open(c, "today")).setDeleteIntent(send(c, GONE, "", false)).setOnlyAlertOnce(true).setOngoing(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE).setPublicVersion(base(c).setContentTitle("Sorted").setContentText(g.word("locked")).build());
        if (said) {
            String id = prefs(c).getString("stay.id", "");
            b.setContentTitle(prefs(c).getString("stay.title", "")).setContentText(prefs(c).getString("stay.text", ""));
            if (id.isEmpty()) b.addAction(type(c, g)); else b.addAction(action(g.word("undo"), send(c, UNDO, id, false))).addAction(action(g.word("change"), Widget.open(c, "entry:" + id)));
        } else {
            b.setStyle(new Notification.DecoratedCustomViewStyle()).setCustomContentView(head(c, x, R.layout.stay)).setCustomBigContentView(body(c, g, s, x));
            JSONArray l = s.optJSONArray("buttons");
            for (int k = 0; l != null && k < l.length() && k < 3; k++) {
                String w = l.optString(k); int n = g.all.optInt("sort");
                b.addAction(w.equals("add") ? type(c, g) : action(w.equals("sort") && n > 0 ? g.word(w) + " " + n : g.word(w), Widget.open(c, w.equals("sort") ? "review" : w)));
            }
        }
        try { m.notify(TAG, 1, b.build()); } catch (RuntimeException e) { android.util.Log.w("Sorted", "the notification that stays could not show: " + e.getClass().getSimpleName()); }
    }
    private static Notification.Builder base(Context c) { return new Notification.Builder(c, CHANNEL).setSmallIcon(R.drawable.note).setColor(0xFF7AA3DC).setShowWhen(false).setGroup(TAG); }

    private static RemoteViews head(Context c, JSONObject x, int layout) {
        RemoteViews v = new RemoteViews(c.getPackageName(), layout);
        Glance.text(v, R.id.line, x.optString("line", "Sorted")); Glance.text(v, R.id.sum, x.optString("sum"));
        v.setOnClickPendingIntent(R.id.add, Widget.open(c, "quick"));
        return v;
    }
    private static RemoteViews body(Context c, Glance g, JSONObject s, JSONObject x) {
        RemoteViews v = head(c, x, R.layout.stay_open); boolean bare = s.optString("shows").equals("none");
        Glance.share(v, R.id.share, bare ? -1 : x.optInt("share", -1));
        v.removeAllViews(R.id.list); v.setViewVisibility(R.id.list, bare ? View.GONE : View.VISIBLE);
        if (bare) return v;
        if (!x.optString("spent").isEmpty() && !s.optString("shows").equals("spent")) v.addView(R.id.list, row(c, g.word("spent"), x.optString("spent")));
        JSONArray due = x.optJSONArray("due"), d = due == null ? null : due.optJSONArray(0);
        if (d != null) v.addView(R.id.list, row(c, d.optString(0) + ", " + d.optString(1).toLowerCase(Locale.ROOT), d.optString(2)));
        return v;
    }
    private static RemoteViews row(Context c, String name, String amount) { RemoteViews r = new RemoteViews(c.getPackageName(), R.layout.stay_row); r.setTextViewText(R.id.name, name); Glance.text(r, R.id.amount, amount); return r; }

    private static Notification.Action action(String label, PendingIntent p) { return new Notification.Action.Builder((android.graphics.drawable.Icon) null, label, p).build(); }
    private static Notification.Action type(Context c, Glance g) {
        Notification.Action.Builder b = new Notification.Action.Builder((android.graphics.drawable.Icon) null, g.word("add"), send(c, TYPED, "", true)).addRemoteInput(new RemoteInput.Builder(WORDS).setLabel(g.word("hint")).build());
        // Nobody else should add payments on a locked phone.
        if (Build.VERSION.SDK_INT >= 31) b.setAuthenticationRequired(true);
        return b.build();
    }
    /** @param filled Android has to be able to put in what was typed */
    private static PendingIntent send(Context c, String what, String id, boolean filled) {
        Intent i = new Intent(c, Reminder.class).setAction(what).putExtra("id", id); if (!id.isEmpty()) i.setData(Uri.fromParts("stay", id, null));
        return PendingIntent.getBroadcast(c, 9, i, PendingIntent.FLAG_UPDATE_CURRENT | (!filled ? PendingIntent.FLAG_IMMUTABLE : Build.VERSION.SDK_INT >= 31 ? PendingIntent.FLAG_MUTABLE : 0));
    }

    /** One of its own actions came back. True when it was one of them. */
    static boolean came(final Context c, Intent i, final Runnable done) {
        String a = i.getAction();
        if (AGAIN.equals(a)) { draw(c); done.run(); return true; }
        if (GONE.equals(a)) {
            JSONObject s = Glance.of(c).all.optJSONObject("stay");
            if (s != null && !s.optBoolean("back", true)) prefs(c).edit().putBoolean("stay.gone", true).apply();
            draw(c); done.run(); return true;
        }
        if (UNDO.equals(a)) {
            Engine.ask(c, "undoTyped", Arrays.asList(i.getStringExtra("id")), new Engine.Done() { public void done(Object x) { said(c, null); done.run(); } });
            return true;
        }
        if (!TYPED.equals(a)) return false;
        Bundle b = RemoteInput.getResultsFromIntent(i); CharSequence t = b == null ? null : b.getCharSequence(WORDS);
        // Android shows a turning wheel until it is drawn again, so there is an answer in any case.
        Engine.ask(c, "typed", Arrays.asList(t == null ? "" : t.toString()), new Engine.Done() { public void done(Object x) {
            Glance g = Glance.of(c); said(c, x instanceof List && ((List<?>) x).size() == 3 ? (List<?>) x : Arrays.asList(g.word("failed"), g.word("again"), "")); done.run();
        } });
        return true;
    }
    private static void said(Context c, List<?> l) {
        SharedPreferences.Editor e = prefs(c).edit();
        if (l == null) e.remove("stay.until"); else e.putLong("stay.until", System.currentTimeMillis() + SAID).putString("stay.title", String.valueOf(l.get(0))).putString("stay.text", String.valueOf(l.get(1))).putString("stay.id", String.valueOf(l.get(2)));
        e.apply(); draw(c);
    }
    /** A new morning, or switched on again: it may show. */
    static void back(Context c) { prefs(c).edit().remove("stay.gone").remove("stay.until").apply(); draw(c); }
}
