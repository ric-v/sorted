package app.sorted;

import java.text.SimpleDateFormat;
import java.util.*;
import org.json.*;

/** Statement rows and captured payments as one list, with every edit applied. The app's pages build the same list in app.js. */
public final class Rows {
    public static final class Row {
        public String id, day, payee, was, account, category; public long paise, mine; public boolean out, hist, everyday;
    }

    public static List<Row> all(JSONObject hist, Ledger l, JSONObject dup, TimeZone tz) throws JSONException {
        List<Row> out = new ArrayList<Row>(); Map<String, Row> by = new HashMap<String, Row>();
        JSONObject he = l.d.getJSONObject("hedits"), hr = l.d.getJSONObject("hrules"), ha = l.d.getJSONObject("hruleAt");
        JSONArray h = hist == null ? null : hist.optJSONArray("rows");
        for (int i = 0; h != null && i < h.length(); i++) {
            JSONArray a = h.getJSONArray(i); JSONObject m = a.optJSONObject(6), x = he.optJSONObject("h:" + a.getString(0));
            Row r = new Row(); r.hist = true; r.id = a.getString(0); r.day = a.getString(1); r.account = a.getString(2); r.payee = r.was = a.getString(3);
            r.paise = Math.abs(a.getLong(4)); r.out = a.getLong(4) < 0; r.category = a.getString(5);
            long u = m == null ? 0 : m.optLong("u"); String from = m == null || m.optString("o").isEmpty() ? r.category : m.getString("o"), k = hr.length() == 0 ? "" : Ledger.key(r.payee) + "|" + from;
            if (x == null) { if (hr.length() > 0 && hr.has(k) && ha.optLong(k) > u) r.category = hr.getString(k); }
            else if (x.optLong("ut") > u) { if (!x.optString("category").isEmpty()) r.category = x.getString("category"); if (!x.optString("payee").isEmpty()) r.payee = x.getString("payee"); }
            JSONArray w = x != null && x.optLong("ut") > u && x.has("split") ? x.getJSONArray("split") : m == null ? null : m.optJSONArray("w"); r.mine = r.paise - others(w);
            r.everyday = Portable.group(r.category).equals("everyday");
            out.add(r); by.put(r.id, r);
        }
        SimpleDateFormat f = new SimpleDateFormat("yyyy-MM-dd", Locale.ROOT); f.setTimeZone(tz);
        JSONArray es = l.d.getJSONArray("entries");
        for (int i = 0; i < es.length(); i++) {
            JSONObject e = es.getJSONObject(i); if (!e.optString("status").equals("ok")) continue;
            Row s = by.get(dup.optString(e.getString("id")));
            if (s != null) {
                if (s.mine == s.paise && !he.has("h:" + s.id)) s.mine = s.paise - others(e.optJSONArray("split"));
                if (!s.id.equals(e.optString("dup")) && (e.optBoolean("edited") || e.optBoolean("manual")) && !e.optString("category").isEmpty() && e.optBoolean("spending") && !he.has("h:" + s.id)) {
                    s.category = e.getString("category"); s.everyday = Portable.group(s.category).equals("everyday");
                }
                continue;
            }
            Row r = new Row(); r.id = e.getString("id"); r.day = f.format(new Date(e.getLong("at"))); r.payee = r.was = e.optString("payee"); r.account = e.optString("account");
            r.paise = e.getLong("paise"); r.mine = r.paise - others(e.optJSONArray("split")); r.out = e.getBoolean("out"); r.category = e.optString("category");
            r.everyday = r.out && e.optBoolean("spending") && Portable.group(r.category).equals("everyday");
            out.add(r);
        }
        return out;
    }

    /** What others owe for a split payment, in paise. Only your own part counts as spending. */
    static long others(JSONArray split) throws JSONException { long t = 0; for (int i = 0; split != null && i < split.length(); i++) t += Math.round(split.getJSONObject(i).getDouble("amount") * 100); return t; }

    // The same names as BL in app.js.
    private static String[] cats(JSONObject b) throws JSONException {
        JSONArray c = b.optJSONArray("categories");
        if (c != null) { String[] s = new String[c.length()]; for (int i = 0; i < s.length; i++) s[i] = c.getString(i); return s; }
        String n = b.getString("category"), k = n.toLowerCase(Locale.ROOT);
        return new String[]{k.startsWith("rent") ? "Rent" : k.startsWith("internet") ? "Internet, rentals, subscriptions" : k.startsWith("other day") ? "Other day-to-day" : k.contains("not itemised") ? "Card bills without details" : n};
    }

    /** Budget lines with a limit for one month: name, limit and amount spent, in paise. */
    public static JSONArray budget(JSONObject hist, Ledger l, List<Row> rows, String month) throws JSONException {
        JSONArray lines = new JSONArray(), out = new JSONArray(); JSONObject mine = l.d.getJSONObject("limits"); Set<String> names = new HashSet<String>();
        JSONArray b = hist == null ? null : hist.optJSONArray("budget");
        for (int i = 0; b != null && i < b.length(); i++) { lines.put(b.getJSONObject(i)); names.add(b.getJSONObject(i).getString("category")); }
        for (Iterator<String> i = mine.keys(); i.hasNext();) { String n = i.next(); if (!names.contains(n)) lines.put(new JSONObject().put("category", n).put("limit", 0)); }
        double share = 0; JSONObject fc = hist == null || hist.optJSONObject("plan") == null ? null : hist.getJSONObject("plan").optJSONObject("fixed_costs");
        if (fc != null) for (Iterator<String> i = fc.keys(); i.hasNext();) share += Math.max(0, -fc.getDouble(i.next()));
        long[] spent = new long[lines.length()]; Map<String, Integer> byCat = new HashMap<String, Integer>(), byPayee = new LinkedHashMap<String, Integer>();
        for (int i = lines.length() - 1; i >= 0; i--) {
            JSONObject x = lines.getJSONObject(i); JSONArray p = x.optJSONArray("payees");
            for (String c : cats(x)) byCat.put(c, i);
            for (int j = 0; p != null && j < p.length(); j++) byPayee.put(Ledger.key(p.getString(j)), i);
        }
        for (Row r : rows) {
            if (!r.everyday || !r.day.startsWith(month)) continue;
            Integer n = null; String k = Ledger.key(r.payee);
            for (Map.Entry<String, Integer> p : byPayee.entrySet()) if (k.contains(p.getKey())) { n = p.getValue(); break; }
            if (n == null) n = byCat.get(r.category);
            if (n != null) spent[n] += r.out ? r.mine : -r.mine;
        }
        for (int i = 0; i < spent.length; i++) {
            JSONObject x = lines.getJSONObject(i), m = mine.optJSONObject(x.getString("category"));
            double lim = m != null && m.getLong("ut") > x.optLong("u") ? m.getDouble("limit") : x.getDouble("limit");
            boolean rent = Arrays.asList(cats(x)).contains("Rent");
            out.put(new JSONObject().put("name", x.getString("category")).put("title", rent ? "Rent and home costs" : cats(x).length == 1 ? cats(x)[0] : x.getString("category"))
                .put("limit", Math.round((lim + (rent ? share : 0)) * 100)).put("spent", spent[i]));
        }
        return out;
    }

    /** Lines that have just passed 80% or 100% of their limit this month. Each step is told once. */
    public static List<String> warnings(JSONArray budget, Ledger l, String month) throws JSONException {
        List<String> out = new ArrayList<String>(); JSONObject seen = l.d.getJSONObject("warned");
        if (!seen.optString("month").equals(month)) { seen = new JSONObject().put("month", month); l.d.put("warned", seen); }
        for (int i = 0; i < budget.length(); i++) {
            JSONObject b = budget.getJSONObject(i); long lim = b.getLong("limit"), sp = b.getLong("spent"); String n = b.getString("name");
            // A fixed cost that lands exactly on its limit is not news.
            boolean fixed = b.getString("title").matches("Rent.*|Car loan.*|Insurance|Internet.*");
            int step = lim <= 0 ? 0 : sp > lim ? 100 : !fixed && sp >= lim * 8 / 10 && sp < lim ? 80 : 0;
            if (step <= seen.optInt(n)) continue;
            seen.put(n, step); String t = b.getString("title");
            out.add(step == 100 ? t + ": " + rupees(sp - lim) + " over the limit of " + rupees(lim) : t + ": " + rupees(lim - sp) + " left of " + rupees(lim));
        }
        return out;
    }

    /** Spending of one week that starts on the given day, without rent, the EMI and insurance. The same as week() in plan.js. */
    public static long week(List<Row> rows, String from) throws JSONException {
        long t = 0;
        for (Row r : rows) { if (!r.everyday || r.category.matches("Rent|Car loan EMI|Insurance")) continue; long d = Bills.days(r.day, from); if (d >= 0 && d < 7) t += r.out ? r.mine : -r.mine; }
        return t;
    }
    /** False where statements and alerts cover too little of the week that starts on the given day to compare it. The same as weekly() in plan.js. */
    public static boolean covered(JSONObject hist, JSONArray entries, List<Row> rows, String from, TimeZone tz) throws JSONException {
        JSONObject thr = hist == null ? null : hist.optJSONObject("through"); if (thr == null) return true;
        List<Row> gone = new ArrayList<Row>(); String to = Portable.day(Portable.utc(from) + 6);
        for (Row r : rows) {
            if (!thr.has(r.account) || thr.getString(r.account).compareTo(to) >= 0) continue; boolean seen = false;
            for (int i = 0; !seen && i < entries.length(); i++) seen = entries.getJSONObject(i).optString("account").equals(r.account) && Bills.day(entries.getJSONObject(i).getLong("at"), tz).compareTo(from) >= 0;
            if (!seen) gone.add(r);
        }
        long all = 0, late = 0; for (int i = 1; i <= 4; i++) { String f = Portable.day(Portable.utc(from) - 7 * i); all += week(rows, f); late += week(gone, f); }
        return late * 5 <= all;
    }

    /** What is still to come from someone who shares a cost, in paise, and their name. Null when nothing is. The same as shares() in plan.js. */
    public static String waiting(JSONObject hist, List<Row> rows, String month) throws JSONException {
        JSONObject more = hist == null ? null : hist.optJSONObject("more"); JSONArray a = more == null ? null : more.optJSONArray("expected_money");
        for (int i = 0; a != null && i < a.length(); i++) {
            JSONObject x = a.getJSONObject(i); String starts = x.optString("starts"), who = x.getString("name"), from = Bills.plus(month + "-25", -1, 25);
            if (!x.optBoolean("monthly") || starts.length() < 7 || month.compareTo(starts.substring(0, 7)) < 0) continue;
            long left = Math.round(x.getDouble("amount") * 100);
            for (Row r : rows) if (!r.out && r.day.compareTo(from) >= 0 && Arrays.asList(Ledger.key(r.payee).split(" ")).contains(Ledger.key(who))) left -= r.paise;
            if (left > 0) return rupees(left) + " from " + who + " has not arrived yet";
        }
        return null;
    }

    static String rupees(long paise) { return "\u20b9" + java.text.NumberFormat.getIntegerInstance(new Locale("en", "IN")).format(Math.round(paise / 100.0)); }
    private Rows() {}
}
