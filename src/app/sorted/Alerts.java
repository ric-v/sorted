package app.sorted;

import android.app.*;
import android.content.*;
import android.net.Uri;
import android.util.Log;
import java.util.*;
import org.json.*;

/** Takes in a new alert, asks what a payment was for, and warns about budgets and bills. */
final class Alerts {
    static final String TAG = "app.sorted.TAG";
    private static final List<String> FIXED = Arrays.asList("Rent", "Car loan EMI", "Insurance", "Internet, rentals, subscriptions", "Card bills without details", "Wedding", "House move", "One-off purchase", "One-off money back", "To confirm");

    static void take(Context c, final String pkg, final boolean bank, final String label, final String title, final String body, final long when) {
        final String[] id = {""}; final int[] got = {0};
        App.change(c, false, new App.Change() { public boolean run(Ledger l) throws JSONException {
            l.d.getJSONObject("stats").put("last", System.currentTimeMillis()); l.touched = "";
            got[0] = Intake.into(l, pkg, bank, label, title, body, when, TimeZone.getDefault(), null);
            if (got[0] == Intake.PAYMENT) id[0] = l.touched;
            if (got[0] != Intake.NONE) l.d.put("pending", true);
            return true;
        }});
        if (got[0] != Intake.NONE) App.schedule(c);
        newBills(c);
        // An alert still showing from hours ago is taken in, without a question about it.
        if (!id[0].isEmpty() && System.currentTimeMillis() - when < 3600000L) { ask(c, id[0]); warn(c); salary(c, id[0]); }
    }

    /** Tells about a card bill as soon as its alert is read. */
    static void newBills(Context c) {
        List<JSONObject> l;
        synchronized (App.class) { Ledger d = App.ledger(c); l = new ArrayList<JSONObject>(d.fresh); d.fresh.clear(); }
        if (l.isEmpty() || !wants(c, "newBill") || !Reminder.allowed(c)) return;
        for (JSONObject b : l) try {
            String due = b.getString("due"), name = b.getString("name");
            String day = Integer.parseInt(due.substring(8)) + " " + new java.text.DateFormatSymbols(Locale.ENGLISH).getMonths()[Integer.parseInt(due.substring(5, 7)) - 1];
            manager(c).notify("bill:" + name + due, 1, Reminder.builder(c, "newbill", "New card bills").setContentTitle(name + ": " + Rows.rupees(b.getLong("paise"))).setContentText("Due on " + day)
                .setContentIntent(Reminder.open(c, 7, "home")).setAutoCancel(true).setVisibility(Notification.VISIBILITY_PRIVATE).setPublicVersion(Reminder.builder(c, "newbill", "New card bills").setContentTitle("A new card bill").build()).build());
        } catch (Exception e) { Log.w("Sorted", "bill not shown"); }
    }

    private static boolean wants(Context c, String k) { synchronized (App.class) { return App.ledger(c).d.optJSONObject("remind").optBoolean(k); } }

    static List<Rows.Row> rows(Context c) throws JSONException { synchronized (App.class) { return Rows.all(App.hist(c), App.ledger(c), App.matches(c), TimeZone.getDefault()); } }

    /** Asks for a category right after a payment, only when the app does not know it. */
    static void ask(Context c, String id) {
        try {
            JSONObject e = null; boolean open;
            synchronized (App.class) {
                Ledger l = App.ledger(c); JSONArray es = l.d.getJSONArray("entries");
                for (int i = es.length() - 1; i >= 0 && e == null; i--) if (es.getJSONObject(i).getString("id").equals(id)) e = new JSONObject(es.getJSONObject(i).toString());
                open = e != null && e.optString("status").equals("ok") && e.getBoolean("out") && e.optBoolean("spending") && (e.optString("category").isEmpty() || l.loose(e));
            }
            if (!open) { cancel(c, id); return; }
            if (!wants(c, "ask") || !Reminder.allowed(c)) return;
            String who = e.optString("payee"), had = e.optString("category");
            Notification.Builder b = Reminder.builder(c, "ask", "Payments to tag").setContentTitle(Rows.rupees(e.getLong("paise")) + (who.isEmpty() ? " paid" : " to " + who)).setContentText("What was it for?")
                .setContentIntent(Reminder.open(c, id.hashCode(), "entry:" + id)).setAutoCancel(true).setOnlyAlertOnce(true).setVisibility(Notification.VISIBILITY_PRIVATE)
                .setPublicVersion(Reminder.builder(c, "ask", "Payments to tag").setContentTitle("A payment to tag").build());
            for (String k : usual(rows(c), had, Bills.day(System.currentTimeMillis(), TimeZone.getDefault()))) {
                Intent i = new Intent(c, Reminder.class).setAction(TAG).setData(Uri.fromParts("tag", id, k)).putExtra("id", id).putExtra("cat", k);
                b.addAction(new Notification.Action.Builder((android.graphics.drawable.Icon) null, brief(k), PendingIntent.getBroadcast(c, 0, i, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE)).build());
            }
            manager(c).notify("ask:" + id, 1, b.build());
        } catch (Exception x) { Log.w("Sorted", "no question shown"); }
    }

    /** The three categories used most in the last 60 days, for the buttons. */
    static List<String> usual(List<Rows.Row> rows, String had, String today) throws JSONException {
        final Map<String, Integer> n = new LinkedHashMap<String, Integer>();
        for (String s : new String[]{"Eating out and delivery", "Groceries", "Shopping", "Other day-to-day"}) n.put(s, 0);
        for (Rows.Row r : rows) if (r.everyday && r.out && !FIXED.contains(r.category) && !r.category.isEmpty() && Bills.days(r.day, today) > -60) n.put(r.category, (n.containsKey(r.category) ? n.get(r.category) : 0) + 1);
        n.remove(had); n.remove(Ledger.LOOSE);
        List<String> l = new ArrayList<String>(n.keySet());
        Collections.sort(l, new Comparator<String>() { public int compare(String a, String b) { return n.get(b) - n.get(a); } });
        return l.subList(0, Math.min(3, l.size()));
    }
    private static String brief(String c) { return c.startsWith("Eating") ? "Eating out" : c.startsWith("Travel") ? "Travel" : c.startsWith("Fuel") ? "Fuel" : c; }

    /** A category button on the question was tapped. */
    static void tag(Context c, final String id, final String cat) {
        if (id == null || cat == null) return;
        App.change(c, true, new App.Change() { public boolean run(Ledger l) throws JSONException { long now = System.currentTimeMillis(); l.edit(id, new JSONObject().put("category", cat), cat.equals(Ledger.LOOSE), now); l.sorted(id, now); return true; } });
        similar(c, id); cancel(c, id); warn(c);
    }
    static void cancel(Context c, String id) { manager(c).cancel("ask:" + id, 1); }

    /** The salary has arrived, so the payday steps are ready. */
    private static void salary(Context c, String id) {
        try {
            if (!wants(c, "payday") || !Reminder.allowed(c)) return; long p = 0;
            synchronized (App.class) { JSONArray es = App.ledger(c).d.getJSONArray("entries"); for (int i = 0; i < es.length(); i++) if (es.getJSONObject(i).getString("id").equals(id) && es.getJSONObject(i).optString("category").equals("Salary")) p = es.getJSONObject(i).getLong("paise"); }
            if (p > 0) list(c, "payday", "Payday", "Your salary is in", Arrays.asList(Rows.rupees(p) + ". Tap for your payday steps."), "payday", "Payday");
        } catch (Exception e) { Log.w("Sorted", "payday not shown"); }
    }

    /** One quiet note in the morning for everything there is to say: bills, last week on Mondays, and from the 7th a shared cost that has not come in. */
    static void morning(Context c) {
        try {
            if (!Reminder.allowed(c)) return;
            List<String> say = bills(c); String page = "home", title = say.size() == 1 ? "A payment is coming up" : say.size() + " payments are coming up"; int kinds = say.isEmpty() ? 0 : 1;
            final String day = Bills.day(System.currentTimeMillis(), TimeZone.getDefault()); final JSONObject hist = App.hist(c); List<Rows.Row> rows = rows(c);
            boolean monday = Calendar.getInstance().get(Calendar.DAY_OF_WEEK) == Calendar.MONDAY; int dom = Integer.parseInt(day.substring(8));
            if (monday && wants(c, "week") && once(c, "week", day)) {
                String from = back(day, 7); long t = Rows.week(rows, from), usual = 0; for (int i = 1; i <= 4; i++) usual += Rows.week(rows, back(from, 7 * i)); usual /= 4;
                boolean full; synchronized (App.class) { full = Rows.covered(hist, App.ledger(c).d.getJSONArray("entries"), rows, from, TimeZone.getDefault()); }
                long d = usual > 0 ? Math.round((t - usual) * 100.0 / usual) : 0;
                say.add("Last week you spent " + Rows.rupees(t) + (usual <= 0 || !full ? "" : d == 0 ? ", about as usual" : ", " + Math.abs(d) + "% " + (d > 0 ? "above" : "below") + " usual")); kinds++; page = "week"; title = "Your week";
            }
            String w = dom >= 7 && dom <= 10 && wants(c, "shared") ? Rows.waiting(hist, rows, day.substring(0, 7)) : null;
            if (w != null && once(c, "shared", day.substring(0, 7))) { say.add(w); kinds++; page = "shared"; title = "Shared money"; }
            if (kinds > 1) { page = "home"; title = "Good morning"; }
            if (!say.isEmpty()) list(c, "morning", "Morning note", title, say, page, "Your morning note");
        } catch (Exception e) { Log.w("Sorted", "morning note not shown"); }
    }
    static String back(String day, int n) throws JSONException { return Portable.day(Portable.utc(day) - n); }
    private static boolean once(Context c, final String k, final String v) {
        return App.change(c, false, new App.Change() { public boolean run(Ledger l) throws JSONException { JSONObject n = l.d.getJSONObject("nudged"); if (n.optString(k).equals(v)) return false; n.put(k, v); return true; } });
    }

    /** Says once when a budget line passes 80%, and once when it is over. Quiet before the month the plan starts. */
    static void warn(Context c) {
        try {
            if (!wants(c, "limits") || !Reminder.allowed(c)) return;
            final List<String> say = new ArrayList<String>(); final JSONObject hist = App.hist(c);
            final String month = Bills.day(System.currentTimeMillis(), TimeZone.getDefault()).substring(0, 7);
            JSONObject plan = hist == null ? null : hist.optJSONObject("plan");
            if (plan != null && month.compareTo(plan.optString("starts")) < 0) return;
            final List<Rows.Row> rows = rows(c);
            App.change(c, false, new App.Change() { public boolean run(Ledger l) throws JSONException { say.addAll(Rows.warnings(Rows.budget(hist, l, rows, month), l, month)); return !say.isEmpty(); } });
            if (!say.isEmpty()) list(c, "budget", "Budget warnings", say.size() == 1 ? "Budget" : "Budget: " + say.size() + " lines", say, "plan", "A budget update");
        } catch (Exception e) { Log.w("Sorted", "budget not checked"); }
    }

    /** For the morning note: bills due in 3 days, tomorrow and today. Payments the app has only seen repeat are named the day before. */
    private static List<String> bills(Context c) {
        List<String> say = new ArrayList<String>();
        try {
            if (!wants(c, "bills")) return say;
            JSONArray a = upcoming(c);
            for (int i = 0; i < a.length(); i++) {
                JSONObject b = a.getJSONObject(i); long in = b.getLong("in"); boolean seen = b.getString("src").equals("seen");
                if (seen ? in != 1 : in != 3 && in != 1 && in != 0) continue;
                say.add(b.getString("name") + ", " + (seen ? "about " : "") + Rows.rupees(b.getLong("paise")) + (in == 0 ? " today" : in == 1 ? " tomorrow" : " in 3 days"));
            }
        } catch (Exception e) { Log.w("Sorted", "bills not checked"); }
        return say;
    }
    /** Passes a payment's category on to the uncategorised ones like it. Returns how many were changed. */
    static int similar(final Context c, final String id) {
        final int[] n = {0};
        App.change(c, true, new App.Change() { public boolean run(Ledger l) throws JSONException { n[0] = Similar.apply(App.hist(c), l, App.matches(c), id, System.currentTimeMillis(), TimeZone.getDefault()); return true; } });
        return n[0];
    }

    /** False until the data has been read once since the app started. Until then the pages show what they showed last. */
    static volatile boolean ready;
    /** Works out what is on a statement already and what is due, away from the pages. */
    static void warm(Context c) {
        if (ready) return;
        try { App.prepare(c); App.matches(c); upcoming(c); } catch (Exception e) { Log.w("Sorted", "data not ready early"); }
        ready = true; remember(c);
        Runnable r = App.onChange; if (r != null) r.run();
    }
    /** Keeps both for the next opening. */
    static void remember(Context c) {
        if (ready) try { String s; synchronized (App.class) { s = new JSONObject().put("dup", App.matches(c)).put("upcoming", upcoming(c)).put("day", nextDay).toString(); } App.last(c, s); } catch (Exception e) { /* the next opening is slower, nothing more */ }
    }
    /** What was kept, with the days counted from today. */
    static JSONObject last(Context c) {
        try {
            String s = App.last(c); if (s == null) return null;
            JSONObject o = new JSONObject(s); JSONArray a = o.getJSONArray("upcoming"); String today = Bills.day(System.currentTimeMillis(), TimeZone.getDefault());
            for (int i = 0; i < a.length(); i++) a.getJSONObject(i).put("in", Bills.days(a.getJSONObject(i).getString("due"), today));
            return o;
        } catch (JSONException e) { return null; }
    }

    private static JSONArray next; private static int nextAt = -1; private static String nextDay = "";
    static JSONArray upcoming(Context c) throws JSONException {
        String today = Bills.day(System.currentTimeMillis(), TimeZone.getDefault()); Ledger l; JSONObject h, m; int v;
        synchronized (App.class) {
            if (next != null && nextAt == App.version && nextDay.equals(today)) return next;
            l = new Ledger(App.ledger(c).d.toString()); h = App.hist(c); m = App.matches(c); v = App.version;
        }
        // Worked out on a copy, so that nothing else waits for it.
        JSONArray a = Bills.upcoming(l, Rows.all(h, l, m, TimeZone.getDefault()), today);
        synchronized (App.class) { if (v == App.version) { next = a; nextAt = v; nextDay = today; } }
        return a;
    }

    private static void list(Context c, String channel, String name, String title, List<String> lines, String page, String plain) throws Exception {
        Notification.InboxStyle s = new Notification.InboxStyle(); for (String x : lines) s.addLine(x);
        manager(c).notify(channel, 1, Reminder.builder(c, channel, name).setContentTitle(title).setContentText(lines.get(0) + (lines.size() > 1 ? " and more" : "")).setStyle(s).setContentIntent(Reminder.open(c, channel.hashCode(), page)).setAutoCancel(true)
            .setVisibility(Notification.VISIBILITY_PRIVATE).setPublicVersion(Reminder.builder(c, channel, name).setContentTitle(plain).build()).build());
    }
    static NotificationManager manager(Context c) { return (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE); }
    private Alerts() {}
}
