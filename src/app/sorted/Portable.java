package app.sorted;

import java.text.*;
import java.util.*;
import org.json.*;

/** Reads and writes finance.json, the one file that holds all finance data. The file's own guide and schema explain it. */
public final class Portable {
    private static final long DAY = 86400000L;
    private static final List<String> TRANSFER = Arrays.asList("Own transfer", "Card bill (itemised)"), INCOME = Arrays.asList("Salary", "Interest", "Other money in"),
        INVEST = Arrays.asList("Investment", "Investment money back"),
        ONE_OFF = Arrays.asList("Wedding", "House move", "One-off purchase", "One-off money back", "To confirm");

    /** "Sent to family" can name someone too, such as "Sent to Sam and family". The same as FAM in app.js. */
    private static final java.util.regex.Pattern FAMILY = java.util.regex.Pattern.compile("(Sent to|From) (.+ )?family");

    public static boolean family(String cat) { return FAMILY.matcher(cat).matches(); }

    static String group(String cat) {
        return TRANSFER.contains(cat) ? "transfer" : INCOME.contains(cat) ? "income" : INVEST.contains(cat) ? "investing" : family(cat) ? "family" : ONE_OFF.contains(cat) ? "one_off" : "everyday";
    }

    public static boolean is(JSONObject f) { return f.optString("format").equals("personal-finance"); }

    static void need(JSONObject f) throws JSONException {
        if (!is(f) || f.getInt("version") != 1 || f.getJSONArray("transactions").length() == 0) throw new JSONException("not a version 1 finance file");
        f.getJSONArray("categories"); f.getJSONArray("accounts");
    }

    static long paise(JSONObject t) throws JSONException { return Math.round(t.getDouble("amount") * 100); }
    /** Payments that live in this app. All others in the file are shown as history. */
    static boolean ours(JSONObject t) { return t.optString("id").startsWith("phone-"); }

    /** The history the app's pages read: one short row per payment, oldest first. */
    public static JSONObject history(JSONObject f) throws JSONException {
        need(f);
        JSONObject through = new JSONObject();
        JSONArray ac = f.getJSONArray("accounts"), tx = f.getJSONArray("transactions"), used = new JSONArray(), out = new JSONArray();
        for (int i = 0; i < ac.length(); i++) { String t = ac.getJSONObject(i).optString("statements_through"); if (!t.isEmpty()) through.put(ac.getJSONObject(i).getString("name"), t); }
        for (JSONObject t : byDate(tx)) {
            long p = paise(t); utc(t.getString("date"));
            if (ours(t)) continue;
            if (!t.optString("duplicate_of").isEmpty()) { used.put(t.getString("duplicate_of")); continue; }
            if (!t.optString("status").isEmpty()) continue;
            JSONArray r = new JSONArray().put(t.getString("id")).put(t.getString("date")).put(t.getString("account")).put(t.getString("payee")).put(p).put(t.getString("category"));
            JSONObject x = new JSONObject();
            for (String[] k : new String[][]{{"n", "note"}, {"o", "original_category"}, {"r", "ref"}}) if (!t.optString(k[1]).isEmpty()) x.put(k[0], t.getString(k[1]));
            if (!t.optString("source").equals("statement")) x.put("s", t.optString("source"));
            if (!tags(t).isEmpty()) x.put("g", tags(t));
            if (t.optJSONArray("split") != null) x.put("w", t.getJSONArray("split"));
            if (time(t.optString("updated_at")) > 0) x.put("u", time(t.optString("updated_at")));
            out.put(x.length() > 0 ? r.put(x) : r);
        }
        JSONObject learn = f.optJSONObject("payee_categories"), plan = f.optJSONObject("plan");
        JSONArray budget = new JSONArray(), lines = f.optJSONArray("budget");
        for (int i = 0; lines != null && i < lines.length(); i++) {
            JSONObject b = new JSONObject(lines.getJSONObject(i).toString());
            b.getString("category"); b.getDouble("limit"); budget.put(b.put("u", time(b.optString("updated_at"))));
        }
        JSONArray cats = new JSONArray(), fc = f.getJSONArray("categories");
        for (int i = 0; i < fc.length(); i++) if (fc.getJSONObject(i).optString("group").matches("everyday|one_off")) cats.put(fc.getJSONObject(i).getString("name"));
        // Everything the planning pages may need, so that a new section in the file does not need a new app to be read.
        JSONObject more = new JSONObject(); List<String> not = Arrays.asList("transactions", "schema", "guide", "checks", "payee_categories", "budget", "plan", "bills", "settings");
        for (Iterator<String> i = f.keys(); i.hasNext();) { String k = i.next(); if (!not.contains(k)) more.put(k, f.get(k)); }
        more.remove("updated_at");
        return new JSONObject().put("v", 2).put("more", more).put("cats", cats).put("budget", budget).put("plan", plan == null ? new JSONObject() : plan).put("through", through).put("full", f.optString("last_full_month")).put("used", used).put("rows", out).put("learn", learn == null ? new JSONObject() : learn);
    }

    /** Tags are a list in the file and one line of text in the app. */
    static String tags(JSONObject t) throws JSONException {
        JSONArray a = t.optJSONArray("tags"); StringBuilder b = new StringBuilder();
        for (int i = 0; a != null && i < a.length(); i++) b.append(i > 0 ? ", " : "").append(a.getString(i));
        return b.toString();
    }
    private static void extras(JSONObject t, JSONObject e) throws JSONException {
        if (e.has("tags")) {
            JSONArray a = new JSONArray(); for (String s : e.getString("tags").split(",")) if (!s.trim().isEmpty()) a.put(s.trim());
            if (a.length() > 0) t.put("tags", a); else t.remove("tags");
        }
        if (e.has("split")) { if (e.getJSONArray("split").length() > 0) t.put("split", e.getJSONArray("split")); else t.remove("split"); }
    }

    static List<JSONObject> byDate(JSONArray a) throws JSONException {
        List<JSONObject> l = new ArrayList<JSONObject>();
        for (int i = 0; i < a.length(); i++) l.add(a.getJSONObject(i));
        Collections.sort(l, new Comparator<JSONObject>() { public int compare(JSONObject x, JSONObject y) { return x.optString("date").compareTo(y.optString("date")); } });
        return l;
    }

    private static SimpleDateFormat fmt(String p, TimeZone z) { SimpleDateFormat f = new SimpleDateFormat(p, Locale.ROOT); f.setTimeZone(z); return f; }
    static long utc(String day) throws JSONException {
        try { return fmt("yyyy-MM-dd", TimeZone.getTimeZone("UTC")).parse(day).getTime() / DAY; } catch (ParseException e) { throw new JSONException("date"); }
    }

    static String day(long utcDays) { return fmt("yyyy-MM-dd", TimeZone.getTimeZone("UTC")).format(new Date(utcDays * DAY)); }

    /** An updated_at time in milliseconds, or 0 for a row that has none. */
    static long time(String s) {
        if (s.isEmpty()) return 0;
        try { return new SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ssXXX", Locale.ROOT).parse(s.replaceFirst("\\.\\d+", "")).getTime(); } catch (ParseException e) { return 0; }
    }
    public static String iso(long t) { return fmt("yyyy-MM-dd'T'HH:mm:ss'+00:00'", TimeZone.getTimeZone("UTC")).format(new Date(t)); }

    /** Statement rows by rupee amount, to find the captured payments that are already on a statement. */
    public static final class Index {
        private static final class Row { String id, acct, ref; long day, paise; }
        private final Map<Long, List<Row>> by = new HashMap<Long, List<Row>>();
        private final Set<String> ids = new HashSet<String>();

        public Index(JSONObject h) throws JSONException {
            Set<String> used = new HashSet<String>();
            JSONArray u = h.optJSONArray("used"), rows = h.getJSONArray("rows");
            for (int i = 0; u != null && i < u.length(); i++) used.add(u.getString(i));
            SimpleDateFormat f = fmt("yyyy-MM-dd", TimeZone.getTimeZone("UTC"));
            for (int i = 0; i < rows.length(); i++) {
                JSONArray a = rows.getJSONArray(i); JSONObject x = a.optJSONObject(6);
                if (used.contains(a.getString(0)) || x != null && x.has("s")) continue;
                Row r = new Row(); r.id = a.getString(0); r.acct = a.getString(2); r.paise = a.getLong(4); r.ref = x == null ? "" : x.optString("r");
                try { r.day = f.parse(a.getString(1)).getTime() / DAY; } catch (ParseException e) { throw new JSONException("date"); }
                List<Row> l = by.get(rupees(r.paise));
                if (l == null) by.put(rupees(r.paise), l = new ArrayList<Row>());
                l.add(r); ids.add(r.id);
            }
        }
        private static long rupees(long p) { return Long.signum(p) * ((Math.abs(p) + 50) / 100); }

        /** Captured payment id to statement row id. Same reference, or same account and rupee amount with the statement dated 1 day before to 4 days after. */
        public JSONObject match(JSONArray entries, TimeZone tz) throws JSONException {
            List<JSONObject> es = new ArrayList<JSONObject>();
            for (int i = 0; i < entries.length(); i++) if (!entries.getJSONObject(i).optString("status").equals("ignored")) es.add(entries.getJSONObject(i));
            Collections.sort(es, new Comparator<JSONObject>() { public int compare(JSONObject a, JSONObject b) {
                boolean x = a.optString("ref").isEmpty(), y = b.optString("ref").isEmpty();
                return x != y ? (x ? 1 : -1) : Long.compare(a.optLong("at"), b.optLong("at"));
            }});
            JSONObject out = new JSONObject(); Set<String> used = new HashSet<String>(); SimpleDateFormat f = fmt("yyyy-MM-dd", tz);
            for (JSONObject e : es) if (ids.contains(e.optString("dup"))) { used.add(e.getString("dup")); out.put(e.getString("id"), e.getString("dup")); }
            for (JSONObject e : es) {
                if (out.has(e.getString("id")) || e.optBoolean("nodup")) continue;
                List<Row> l = by.get(rupees(e.getBoolean("out") ? -e.getLong("paise") : e.getLong("paise")));
                if (l == null) continue;
                String ref = e.optString("ref"), acct = e.optString("account"); long day = utc(f.format(new Date(e.getLong("at"))));
                Row best = null; long score = Long.MAX_VALUE;
                for (Row r : l) {
                    if (used.contains(r.id)) continue;
                    boolean both = !ref.isEmpty() && !r.ref.isEmpty(); long gap = r.day - day;
                    if (both ? !ref.equals(r.ref) : !(acct.isEmpty() || acct.equals(r.acct)) || gap < -1 || gap > 4) continue;
                    long s = (both ? 0 : 1000000) + Math.abs(gap);
                    if (s < score) { best = r; score = s; }
                }
                if (best != null) { used.add(best.id); out.put(e.getString("id"), best.id); }
            }
            return out;
        }
    }

    /** Takes in payments of this app from the file: those the phone does not have, and those changed elsewhere since. */
    static void pull(JSONObject f, Ledger l, TimeZone tz) throws JSONException {
        JSONArray tx = f.getJSONArray("transactions"), es = l.d.getJSONArray("entries");
        Map<String, JSONObject> have = new HashMap<String, JSONObject>();
        for (int i = 0; i < es.length(); i++) have.put(es.getJSONObject(i).getString("id"), es.getJSONObject(i));
        SimpleDateFormat at = fmt("yyyy-MM-dd HH:mm", tz);
        for (int i = 0; i < tx.length(); i++) {
            JSONObject t = tx.getJSONObject(i);
            if (!ours(t)) continue;
            String id = t.getString("id").substring(6), st = t.optString("status"), c = t.getString("category"), g = group(c), was = "";
            long p = paise(t), ut = time(t.optString("updated_at")), w; JSONObject e = have.get(id);
            if (e != null && ut <= e.getLong("ut")) continue;
            try { w = at.parse(t.getString("date") + " " + (t.optString("time").isEmpty() ? "12:00" : t.optString("time"))).getTime(); } catch (ParseException x) { throw new JSONException("date"); }
            if (e == null) {
                es.put(e = new JSONObject().put("id", id).put("text", t.optString("text")).put("src", new JSONArray()).put("payee", ""));
                if (t.optString("source").equals("logged")) e.put("manual", true);
            } else {
                was = e.optString("dup");
                if (w / 60000 == e.getLong("at") / 60000) w = e.getLong("at");
            }
            if (!t.getString("payee").equals(shown(e.getString("payee")))) e.put("payee", t.getString("payee"));
            e.put("at", w).put("paise", Math.abs(p)).put("out", p < 0).put("account", t.getString("account")).put("ref", t.optString("ref")).put("category", c).put("note", t.optString("note"))
                .put("spending", p < 0 && (g.equals("everyday") || g.equals("one_off"))).put("ut", ut).put("dup", t.optString("duplicate_of"))
                .put("status", st.equals("ignored") ? st : t.optString("missing").contains("is this a payment") ? "unsure" : "ok");
            set(e, "first", t.optString("original_category"));
            if (e.has("tags") || !tags(t).isEmpty()) e.put("tags", tags(t));
            if (t.optJSONArray("split") != null) e.put("split", t.getJSONArray("split")); else e.remove("split");
            if (!was.isEmpty() && e.getString("dup").isEmpty()) e.put("nodup", true);
        }
    }

    /** A payee as saved: a UPI address can be a phone number. */
    static String shown(String payee) { return payee.replaceAll("\\d{7,}", "#"); }

    /** Alert wording without links, account numbers or phone numbers, as in the rest of the file. */
    static String mask(String t) {
        return t.replaceAll("(?i)https?:\\S*", "").replaceAll("[X*]{3,}\\d*", "#").replaceAll("\\d{4,}", "#").replaceAll("\\d[\\d ]{2,}\\d", "#").replaceAll("\\s+", " ").trim();
    }

    private static void set(JSONObject o, String k, String v) throws JSONException { if (v.isEmpty()) o.remove(k); else o.put(k, v); }
    private static void category(JSONObject t, String c) throws JSONException {
        String first = t.optString("original_category"); if (first.isEmpty()) first = t.optString("category");
        t.put("category", c); set(t, "original_category", first.equals(c) ? "" : first);
    }
    /** The app's own words for money in and card bills, in the file's words. */
    static String fileCategory(JSONObject e, String c) throws JSONException {
        boolean out = e.getBoolean("out");
        if (c.equals("Money in")) return "Other money in";
        if (c.equals("Card bill")) return "Card bill (itemised)";
        if (!e.optBoolean("spending") && (c.isEmpty() || group(c).equals("everyday"))) return out ? "Own transfer" : "Other money in";
        return c;
    }

    /**
     * Merges the phone's payments and edits into the latest file, and the file's newer changes into the ledger. For the same row the newer updated_at wins.
     * Sections, rows and fields the app does not use stay as they were. Returns null when the file needs no change.
     * A loaded file, if any, is a version made elsewhere whose changes are not in the latest file yet.
     */
    public static String merge(String latest, String loaded, Ledger l, long now, TimeZone tz) throws JSONException {
        JSONObject f = new JSONObject(latest); need(f);
        String before = body(f), changed = f.optString("updated_at");
        // The phone's own saves say nothing new about the sections, so they do not count here.
        if (!changed.equals(l.d.optString("wroteAt"))) l.d.put("sectionsAt", Math.max(l.d.optLong("sectionsAt"), time(changed)));
        if (loaded != null) { JSONObject g = new JSONObject(loaded); need(g); history(g); take(f, g, l); }
        pull(f, l, tz);
        JSONObject dup = new Index(history(f)).match(l.d.getJSONArray("entries"), tz), he = l.d.getJSONObject("hedits"), hr = l.d.getJSONObject("hrules"), ha = l.d.getJSONObject("hruleAt");
        JSONArray es = l.d.getJSONArray("entries"), tx = f.getJSONArray("transactions");
        Map<String, JSONObject> rows = new LinkedHashMap<String, JSONObject>();
        for (int i = 0; i < tx.length(); i++) {
            JSONObject t = tx.getJSONObject(i); rows.put(t.getString("id"), t);
            if (ours(t)) continue;
            JSONObject x = he.optJSONObject("h:" + t.getString("id")); long ut = time(t.optString("updated_at"));
            if (x != null) {
                if (x.getLong("ut") <= ut) continue;
                if (!x.optString("category").isEmpty()) category(t, x.getString("category"));
                if (!x.optString("payee").isEmpty()) t.put("payee", x.getString("payee"));
                set(t, "note", x.optString("note")); extras(t, x); t.put("updated_at", iso(x.getLong("ut")));
                continue;
            }
            String from = t.optString("original_category"); if (from.isEmpty()) from = t.getString("category");
            String k = Ledger.key(t.getString("payee")) + "|" + from;
            if (hr.has(k) && ha.getLong(k) > ut && !hr.getString(k).equals(t.getString("category"))) { category(t, hr.getString(k)); t.put("updated_at", iso(ha.getLong(k))); }
        }
        SimpleDateFormat day = fmt("yyyy-MM-dd", tz), time = fmt("HH:mm", tz);
        for (int i = 0; i < es.length(); i++) {
            JSONObject e = es.getJSONObject(i); String id = "phone-" + e.getString("id"), st = e.optString("status"), row = dup.optString(e.getString("id"));
            JSONObject t = rows.get(id);
            boolean found = !row.isEmpty() && !row.equals(e.optString("dup"));
            if (found) { e.put("dup", row); Ledger.touch(e, now, 0); }
            if (t != null && time(t.optString("updated_at")) >= e.getLong("ut")) continue;
            String miss = Ledger.missing(e), acct = e.optString("account"), c = fileCategory(e, e.optString("category"));
            if (st.equals("ignored")) {
                if (t == null && acct.isEmpty()) continue; // Never was a payment, and never reached the file.
                if (c.isEmpty()) c = "To confirm";
            } else if (acct.isEmpty() && miss.isEmpty()) miss = "account";
            if (t == null) rows.put(id, t = new JSONObject().put("id", id));
            Date at = new Date(e.getLong("at"));
            t.put("date", day.format(at)).put("time", time.format(at)).put("account", acct).put("payee", shown(e.optString("payee")))
                .put("amount", (e.getBoolean("out") ? -1 : 1) * e.getLong("paise") / 100.0).put("category", c).put("source", e.optBoolean("manual") ? "logged" : "phone").put("updated_at", iso(e.getLong("ut")));
            String first = e.optString("first"); if (!first.isEmpty()) first = fileCategory(e, first);
            set(t, "original_category", first.equals(c) ? "" : first); set(t, "ref", e.optString("ref")); set(t, "text", mask(e.optString("text"))); set(t, "note", e.optString("note"));
            set(t, "status", st.equals("ignored") ? st : miss.isEmpty() ? "" : "needs detail"); set(t, "missing", st.equals("ignored") ? "" : miss); set(t, "duplicate_of", row); extras(t, e);
            // What you chose for the alert also counts for the statement row that replaces it.
            if (found && (e.optBoolean("edited") || e.optBoolean("manual"))) {
                JSONObject s = rows.get(row); String old = s.toString();
                if (!e.optString("category").isEmpty() && e.optBoolean("spending") && !he.has("h:" + row)) category(s, c);
                if (!e.optString("note").isEmpty() && s.optString("note").isEmpty()) s.put("note", e.getString("note"));
                if (s.optJSONArray("tags") == null && s.optJSONArray("split") == null && !he.has("h:" + row)) extras(s, e);
                if (!s.toString().equals(old)) s.put("updated_at", iso(Math.max(e.getLong("ut"), time(s.optString("updated_at")) + 1000)));
            }
        }
        limits(f, l); balances(f, l); bills(f, l); prefs(f, l);
        JSONArray own = l.d.getJSONArray("cats");
        for (int i = 0; i < own.length(); i++) if (!named(f.getJSONArray("categories"), own.getString(i))) f.getJSONArray("categories").put(new JSONObject().put("name", own.getString(i)).put("group", "everyday"));
        JSONArray all = new JSONArray(); for (JSONObject t : rows.values()) all.put(t);
        JSONArray sorted = new JSONArray(); for (JSONObject t : byDate(all)) sorted.put(t);
        f.put("transactions", sorted);
        for (JSONObject t : rows.values()) {
            String a = t.getString("account"), c = t.getString("category");
            if (!a.isEmpty() && !named(f.getJSONArray("accounts"), a)) f.getJSONArray("accounts").put(new JSONObject().put("name", a).put("type", a.equals("Cash") ? "cash" : a.contains("card") ? "credit_card" : "bank"));
            if (!c.isEmpty() && !named(f.getJSONArray("categories"), c)) f.getJSONArray("categories").put(new JSONObject().put("name", c).put("group", group(c)));
        }
        l.d.put("full", true);
        if (body(f).equals(before)) return null;
        l.d.put("wroteAt", iso(now));
        return write(f.put("checks", checks(f)).put("updated_at", iso(now)));
    }

    /** Choices made on the planning pages, both ways by the newer updated_at. */
    private static void prefs(JSONObject f, Ledger l) throws JSONException {
        JSONArray a = f.optJSONArray("settings"), out = new JSONArray(); JSONObject p = l.d.getJSONObject("prefs"); Set<String> seen = new HashSet<String>();
        for (int i = 0; a != null && i < a.length(); i++) {
            JSONObject t = a.getJSONObject(i); String id = t.optString("id"); long ut = time(t.optString("updated_at")); JSONObject x = p.optJSONObject(id);
            if (id.isEmpty() || !seen.add(id)) continue;
            if (x == null || ut > x.getLong("ut")) p.put(id, x = new JSONObject().put("value", t.isNull("value") ? JSONObject.NULL : t.get("value")).put("ut", ut));
            out.put(ut >= x.getLong("ut") ? t : t.put("value", x.get("value")).put("updated_at", iso(x.getLong("ut"))));
        }
        for (Iterator<String> i = p.keys(); i.hasNext();) { String id = i.next(); if (!seen.contains(id)) out.put(new JSONObject().put("id", id).put("value", p.getJSONObject(id).get("value")).put("updated_at", iso(p.getJSONObject(id).getLong("ut")))); }
        if (out.length() > 0 || a != null) f.put("settings", out);
    }

    /** Bills you added, both ways by the newer updated_at, and bills announced by banks, for others to read. */
    private static void bills(JSONObject f, Ledger l) throws JSONException {
        JSONArray a = f.optJSONArray("bills"), mine = l.d.getJSONArray("myBills"), said = l.d.getJSONArray("bills"), out = new JSONArray();
        Map<String, JSONObject> have = new LinkedHashMap<String, JSONObject>(); Set<String> seen = new HashSet<String>();
        for (int i = 0; i < mine.length(); i++) have.put("phone-bill-" + mine.getJSONObject(i).getString("id"), mine.getJSONObject(i));
        Set<String> known = new HashSet<String>(); for (int i = 0; i < said.length(); i++) known.add(announced(said.getJSONObject(i)));
        for (int i = 0; a != null && i < a.length(); i++) {
            JSONObject t = a.getJSONObject(i); String id = t.optString("id"); JSONObject b = have.get(id);
            if (t.optString("source").equals("alert")) { if (!known.contains(id)) out.put(t); continue; }
            if (!id.startsWith("phone-bill-")) { out.put(t); continue; }
            if (b == null || time(t.optString("updated_at")) > b.getLong("ut")) {
                if (b == null) mine.put(b = new JSONObject().put("id", id.substring(11)));
                b.put("name", t.getString("name")).put("paise", Math.round(t.getDouble("amount") * 100)).put("due", t.getString("due")).put("monthly", t.optBoolean("monthly")).put("gone", t.optString("status").equals("ignored")).put("ut", time(t.optString("updated_at")));
                have.put(id, b);
            }
            seen.add(id); out.put(row(t, b));
        }
        for (Map.Entry<String, JSONObject> b : have.entrySet()) if (!seen.contains(b.getKey())) out.put(row(new JSONObject().put("id", b.getKey()), b.getValue()));
        for (int i = 0; i < said.length(); i++) {
            JSONObject b = said.getJSONObject(i);
            out.put(new JSONObject().put("id", announced(b)).put("name", b.getString("name")).put("account", b.getString("account")).put("amount", b.getLong("paise") / 100.0).put("due", b.getString("due")).put("source", "alert").put("updated_at", b.getString("at") + "T00:00:00+00:00"));
        }
        if (out.length() > 0 || a != null) f.put("bills", out);
    }
    private static String announced(JSONObject b) throws JSONException { return "alert-" + Ledger.key(b.getString("name")).replace(' ', '-') + "-" + b.getString("due"); }
    private static JSONObject row(JSONObject t, JSONObject b) throws JSONException {
        t.put("name", b.getString("name")).put("amount", b.getLong("paise") / 100.0).put("due", b.getString("due")).put("monthly", b.optBoolean("monthly")).put("source", "logged").put("updated_at", iso(b.getLong("ut")));
        set(t, "status", b.optBoolean("gone") ? "ignored" : ""); return t;
    }

    /** Bank balances from alerts, with the time each was true. Card limits stay on the phone. */
    private static void balances(JSONObject f, Ledger l) throws JSONException {
        JSONObject b = l.d.getJSONObject("balances"); JSONArray a = f.getJSONArray("accounts");
        for (int i = 0; i < a.length(); i++) {
            JSONObject x = a.getJSONObject(i), m = b.optJSONObject(x.getString("name"));
            if (m == null || x.optString("type").equals("credit_card") || time(x.optString("balance_as_of")) >= m.getLong("at") / 1000 * 1000) continue;
            x.put("balance", m.getLong("paise") / 100.0).put("balance_as_of", iso(m.getLong("at")));
        }
    }

    /** Limits changed on the phone, by the same rule as rows: the newer updated_at wins. */
    private static void limits(JSONObject f, Ledger l) throws JSONException {
        JSONObject mine = l.d.getJSONObject("limits");
        if (mine.length() == 0) return;
        if (f.optJSONArray("budget") == null) f.put("budget", new JSONArray());
        JSONArray b = f.getJSONArray("budget");
        for (Iterator<String> i = mine.keys(); i.hasNext();) {
            String line = i.next(); JSONObject x = mine.getJSONObject(line), row = null;
            for (int j = 0; j < b.length(); j++) if (line.equals(b.getJSONObject(j).optString("category"))) row = b.getJSONObject(j);
            if (row != null && time(row.optString("updated_at")) >= x.getLong("ut")) continue;
            if (row == null) b.put(row = new JSONObject().put("category", line).put("now", x.getDouble("now")).put("note", ""));
            row.put("limit", x.getDouble("limit")).put("updated_at", iso(x.getLong("ut")));
        }
    }

    /** Adds a loaded file to the latest one: its new rows, its newer rows, and its sections unless they are older than the ones here. */
    private static void take(JSONObject f, JSONObject g, Ledger l) throws JSONException {
        long at = time(g.optString("updated_at")); boolean newer = at >= l.d.optLong("sectionsAt");
        JSONArray a = f.getJSONArray("transactions"), b = g.getJSONArray("transactions");
        Map<String, Integer> where = new HashMap<String, Integer>();
        for (int i = 0; i < a.length(); i++) where.put(a.getJSONObject(i).getString("id"), i);
        for (int i = 0; i < b.length(); i++) {
            JSONObject t = b.getJSONObject(i); Integer k = where.get(t.getString("id"));
            if (k == null) { a.put(t); continue; }
            long x = time(a.getJSONObject(k).optString("updated_at")), y = time(t.optString("updated_at"));
            if (y > x || y == x && newer) a.put(k, t);
        }
        if (!newer) return;
        for (Iterator<String> i = g.keys(); i.hasNext();) { String k = i.next(); if (!k.equals("transactions") && !k.equals("checks") && !k.equals("updated_at")) f.put(k, g.get(k)); }
        l.d.put("sectionsAt", at);
    }

    /** Everything but the totals and the time, to see whether a save is needed. */
    private static String body(JSONObject f) throws JSONException {
        StringBuilder b = new StringBuilder();
        for (Iterator<String> i = f.keys(); i.hasNext();) { String k = i.next(); if (!k.equals("checks") && !k.equals("updated_at")) b.append(k).append(f.get(k)); }
        return b.toString();
    }

    private static boolean named(JSONArray a, String n) throws JSONException { for (int i = 0; i < a.length(); i++) if (n.equals(a.getJSONObject(i).optString("name"))) return true; return false; }

    static JSONObject checks(JSONObject f) throws JSONException {
        Set<String> ev = new HashSet<String>(); JSONArray cs = f.getJSONArray("categories"), tx = f.getJSONArray("transactions");
        for (int i = 0; i < cs.length(); i++) if (cs.getJSONObject(i).optString("group").equals("everyday")) ev.add(cs.getJSONObject(i).getString("name"));
        long sum = 0; TreeMap<String, Long> m = new TreeMap<String, Long>();
        for (int i = 0; i < tx.length(); i++) {
            JSONObject t = tx.getJSONObject(i); long p = paise(t); sum += p;
            if (!ev.contains(t.getString("category")) || !t.optString("duplicate_of").isEmpty() || !t.optString("status").isEmpty()) continue;
            String k = t.getString("date").substring(0, 7); Long v = m.get(k); m.put(k, (v == null ? 0 : v) - p);
        }
        JSONObject by = new JSONObject(); for (Map.Entry<String, Long> x : m.entrySet()) by.put(x.getKey(), x.getValue() / 100.0);
        return new JSONObject().put("transactions", tx.length()).put("sum_of_amounts", sum / 100.0).put("everyday_spending_by_month", by);
    }

    /** One record per line, so the file can be read by eye and by line tools. */
    static String write(JSONObject f) throws JSONException {
        StringBuilder b = new StringBuilder("{\n");
        for (Iterator<String> i = f.keys(); i.hasNext();) {
            String k = i.next(); Object v = f.get(k);
            b.append(' ').append(JSONObject.quote(k)).append(": ");
            if (v instanceof JSONArray) {
                JSONArray a = (JSONArray) v; b.append('[');
                for (int j = 0; j < a.length(); j++) b.append(j > 0 ? ",\n  " : "\n  ").append(value(a.get(j)));
                b.append("\n ]");
            } else b.append(k.equals("guide") || k.equals("plan") ? ((JSONObject) v).toString(2) : value(v));
            b.append(i.hasNext() ? ",\n" : "\n");
        }
        return b.append("}\n").toString();
    }
    private static String value(Object v) throws JSONException { return v instanceof String ? JSONObject.quote((String) v) : v instanceof Number ? JSONObject.numberToString((Number) v) : v.toString(); }
    private Portable() {}
}
