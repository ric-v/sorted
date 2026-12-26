package app.sorted;

import java.util.*;
import java.util.regex.*;
import org.json.*;

/** Bills and regular payments: what banks announce, what repeats every month, and what you add. Days are yyyy-MM-dd. */
public final class Bills {
    private static Pattern p(String s) { return Pattern.compile(s, Pattern.CASE_INSENSITIVE); }
    private static final Pattern DUE = p("total (amt|amount)?\\.? ?(due|payable)|amount due|payment due|bill (of|amount|for|is)|\\bis due\\b|due (on|by|date)|statement|will be (auto[- ]?)?(debited|deducted|charged)");
    private static final Pattern NOT_BILL = p("declined|failed|overdue charges|pre-?approved|\\boffer\\b|\\bconvert\\b.{0,30}\\bemi\\b|loan (of|upto|up to)");
    private static final String MON = "(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*";
    private static final Pattern DATE = p("\\b(\\d{1,2})[-/. ](\\d{1,2})[-/. ](\\d{4}|\\d{2})\\b|\\b(\\d{1,2})(?:st|nd|rd|th)?[-/ ]?" + MON + "[-/, ]*(\\d{4}|\\d{2})?\\b|\\b" + MON + " (\\d{1,2}),? (\\d{4})\\b");
    private static final Pattern AMT = p("(?:\\bRs\\.?|\\bINR|₹)\\s*([0-9][0-9,]*(?:\\.[0-9]{1,2})?)");
    private static final Pattern FOR = p("(?:towards|for|to)\\s+(?!your\\b|rs|inr|₹|payment|bill|the\\b)([A-Za-z][^\\n.,;]{1,40}?)(?=\\s+(?:on|via|from|using|mandate|autopay|with|of|for|is|will|umn)\\b|[.,;\\n(]|$)");

    /** Reads a due notice, or returns null. */
    public static JSONObject read(String title, String body, String account, long when, TimeZone tz) throws JSONException {
        String all = Parser.clean(title) + "\n" + Parser.clean(body);
        if (!DUE.matcher(all).find() || NOT_BILL.matcher(all).find() || Parser.isLoginCode(all)) return null;
        boolean auto = p("will be (auto[- ]?)?(debited|deducted|charged)").matcher(all).find();
        long paise = 0; int score = 0; Matcher m = AMT.matcher(all);
        while (m.find()) {
            String b = all.substring(Math.max(0, m.start() - 34), m.start()).toLowerCase(Locale.ROOT);
            int s = p("min(imum)?\\b.{0,20}$").matcher(b).find() ? 1 : p("(limit|lmt|avl|avbl|bal)\\b.{0,14}$").matcher(b).find() ? 0 : p("total\\b.{0,20}$").matcher(b).find() ? 4 : 3;
            if (s > score) { score = s; paise = Math.round(Double.parseDouble(m.group(1).replace(",", "")) * 100); }
        }
        if (paise <= 0 || score < 3) return null;
        String day = day(when, tz), due = "", near = "";
        for (m = DATE.matcher(all); m.find();) {
            String d = date(m, day); if (d.isEmpty() || days(d, day) < 0 || days(d, day) > 62) continue;
            String b = all.substring(Math.max(0, m.start() - 30), m.start());
            if (p("(due|by|before|pay|debited|deducted|charged)\\b.{0,24}$").matcher(b).find()) { near = d; break; }
            if (due.isEmpty()) due = d;
        }
        if (!near.isEmpty()) due = near;
        if (due.isEmpty()) return null;
        String name = account;
        if (auto) { m = FOR.matcher(Parser.clean(body)); name = m.find() ? m.group(1).trim() : ""; }
        else if (!account.contains("card")) return null; // Only card bills: a bank's other due notices are about loans the regular payments already show.
        if (name.isEmpty()) return null;
        return new JSONObject().put("name", auto ? name : account + " bill").put("account", account).put("paise", paise).put("due", due).put("at", day).put("src", auto ? "auto" : "card");
    }

    private static String date(Matcher m, String near) {
        try {
            int d, mo, y;
            if (m.group(1) != null) { d = Integer.parseInt(m.group(1)); mo = Integer.parseInt(m.group(2)); y = Integer.parseInt(m.group(3)); }
            else if (m.group(4) != null) { d = Integer.parseInt(m.group(4)); mo = month(m.group(5)); y = m.group(6) == null ? 0 : Integer.parseInt(m.group(6)); }
            else { mo = month(m.group(7)); d = Integer.parseInt(m.group(8)); y = Integer.parseInt(m.group(9)); }
            if (mo < 1 || mo > 12 || d < 1 || d > 31) return "";
            if (y == 0) { y = Integer.parseInt(near.substring(0, 4)); if (mo < Integer.parseInt(near.substring(5, 7)) - 1) y++; }
            if (y < 100) y += 2000;
            return String.format(Locale.ROOT, "%04d-%02d-%02d", y, mo, d);
        } catch (NumberFormatException e) { return ""; }
    }
    private static int month(String s) { return "janfebmaraprmayjunjulaugsepoctnovdec".indexOf(s.substring(0, 3).toLowerCase(Locale.ROOT)) / 3 + 1; }

    private static final TimeZone UTC = TimeZone.getTimeZone("UTC");
    static String day(long t, TimeZone tz) { java.text.SimpleDateFormat f = new java.text.SimpleDateFormat("yyyy-MM-dd", Locale.ROOT); f.setTimeZone(tz); return f.format(new Date(t)); }
    static long days(String a, String b) throws JSONException { return Portable.utc(a) - Portable.utc(b); }
    /** The same day n months later, or the last day of a shorter month. */
    static String plus(String day, int n, int dom) {
        int y = Integer.parseInt(day.substring(0, 4)), m = Integer.parseInt(day.substring(5, 7)) - 1 + n; if (m < 0) { m += 12; y--; } y += m / 12; m %= 12;
        Calendar c = new GregorianCalendar(UTC, Locale.ROOT); c.clear(); c.set(y, m, 1);
        return String.format(Locale.ROOT, "%04d-%02d-%02d", y, m + 1, Math.min(dom, c.getActualMaximum(Calendar.DAY_OF_MONTH)));
    }

    /** Keeps an announced bill, once per card or name and due day. */
    static boolean keep(Ledger l, JSONObject b) throws JSONException {
        JSONArray a = l.d.getJSONArray("bills"); String today = b.getString("at");
        JSONArray left = new JSONArray(); boolean same = false;
        for (int i = 0; i < a.length(); i++) {
            JSONObject x = a.getJSONObject(i);
            if (x.getString("name").equals(b.getString("name")) && x.getString("due").equals(b.getString("due"))) { same = true; if (b.getLong("paise") > x.getLong("paise")) x.put("paise", b.getLong("paise")); }
            if (days(x.getString("due"), today) > -60) left.put(x);
        }
        if (!same) left.put(b);
        l.d.put("bills", left); return !same;
    }

    /** Everything due from 10 days ago to 35 days ahead that is not paid, soonest first. */
    public static JSONArray upcoming(Ledger l, List<Rows.Row> rows, String today) throws JSONException {
        List<JSONObject> out = new ArrayList<JSONObject>(); JSONObject off = l.d.getJSONObject("billsOff"), paid = l.d.getJSONObject("billsPaid");
        JSONArray a = l.d.getJSONArray("bills"), mine = l.d.getJSONArray("myBills");
        for (int i = 0; i < a.length(); i++) {
            JSONObject b = a.getJSONObject(i); long got = 0; boolean card = b.getString("src").equals("card"); String n = Ledger.key(b.getString("name"));
            for (Rows.Row r : rows) {
                if (days(r.day, b.getString("at")) < 0) continue;
                if (card ? !r.out && r.account.equals(b.getString("account")) && r.category.startsWith("Card bill") : r.out && r.paise == b.getLong("paise") && days(r.day, b.getString("due")) >= -2 && (Ledger.key(r.payee).contains(n) || n.contains(Ledger.key(r.payee)) && !r.payee.isEmpty())) got += r.paise;
            }
            if (got * 100 >= b.getLong("paise") * 99) continue;
            add(out, new JSONObject(b.toString()).put("key", b.getString("src") + "|" + n), today, off, paid);
        }
        for (int i = 0; i < mine.length(); i++) {
            JSONObject b = mine.getJSONObject(i); if (b.optBoolean("gone")) continue;
            String due = b.getString("due"), key = "me|" + b.getString("id"); int dom = Integer.parseInt(due.substring(8));
            if (b.optBoolean("monthly")) for (int n = 0; n < 1200 && (days(due, today) < -10 || paid.has(key + "|" + due)); n++) due = plus(due, 1, dom);
            add(out, new JSONObject().put("name", b.getString("name")).put("paise", b.getLong("paise")).put("due", due).put("account", "").put("src", "me").put("monthly", b.optBoolean("monthly")).put("key", key), today, off, paid);
        }
        for (JSONObject b : regular(rows, today)) {
            boolean known = false; String n = Ledger.key(b.getString("name"));
            for (JSONObject x : out) { String k = Ledger.key(x.getString("name")); if (Math.abs(days(x.getString("due"), b.getString("due"))) <= 7 && (k.contains(n) || n.contains(k))) known = true; }
            if (!known) add(out, b, today, off, paid);
        }
        Collections.sort(out, new Comparator<JSONObject>() { public int compare(JSONObject x, JSONObject y) { int c = x.optString("due").compareTo(y.optString("due")); return c != 0 ? c : Long.compare(y.optLong("paise"), x.optLong("paise")); } });
        JSONArray r = new JSONArray(); for (JSONObject b : out) r.put(b); return r;
    }
    /** Adds a bill, or changes or removes the one with the given id. */
    public static void mine(Ledger l, JSONObject in, long now) throws JSONException {
        JSONArray a = l.d.getJSONArray("myBills"); JSONObject b = null; String id = in.optString("id");
        for (int i = 0; i < a.length(); i++) if (a.getJSONObject(i).getString("id").equals(id)) b = a.getJSONObject(i);
        if (b == null) { if (!id.isEmpty()) throw new JSONException("no such bill"); b = new JSONObject().put("id", Ledger.id()); }
        if (in.optBoolean("gone")) b.put("gone", true);
        else {
            long p = Math.round(in.getDouble("amount") * 100); String due = in.getString("due"), n = in.getString("name").trim();
            if (p <= 0 || p > 100000000000L || n.isEmpty() || !due.matches("\\d{4}-\\d\\d-\\d\\d")) throw new JSONException("bill");
            Portable.utc(due); b.put("name", n).put("paise", p).put("due", due).put("monthly", in.optBoolean("monthly"));
        }
        if (id.isEmpty()) a.put(b);
        Ledger.touch(b, now, 0);
    }
    private static void add(List<JSONObject> out, JSONObject b, String today, JSONObject off, JSONObject paid) throws JSONException {
        long d = days(b.getString("due"), today);
        if (d >= -10 && d <= 35 && !off.has(b.getString("key")) && !paid.has(b.getString("key") + "|" + b.getString("due"))) out.add(b.put("in", d));
    }

    /** Payments that came about once a month for the last three months or more, at about the same amount. */
    static List<JSONObject> regular(List<Rows.Row> rows, String today) throws JSONException {
        Map<String, List<Rows.Row>> by = new LinkedHashMap<String, List<Rows.Row>>(); List<JSONObject> out = new ArrayList<JSONObject>();
        for (Rows.Row r : rows) {
            if (!r.out || r.payee.isEmpty() || days(r.day, today) < -170 || Portable.group(r.category).equals("transfer") || r.category.startsWith("Card bill")) continue;
            String k = Ledger.key(r.payee); List<Rows.Row> l = by.get(k); if (l == null) by.put(k, l = new ArrayList<Rows.Row>()); l.add(r);
        }
        for (Map.Entry<String, List<Rows.Row>> x : by.entrySet()) {
            List<Rows.Row> l = x.getValue();
            Collections.sort(l, new Comparator<Rows.Row>() { public int compare(Rows.Row p, Rows.Row q) { return q.day.compareTo(p.day); } });
            Set<Rows.Row> used = new HashSet<Rows.Row>();
            for (Rows.Row a : l) {
                if (used.contains(a)) continue;
                List<Rows.Row> near = new ArrayList<Rows.Row>(); for (Rows.Row r : l) if (!used.contains(r) && Math.abs(r.paise - a.paise) * 100 <= a.paise * 12) near.add(r);
                Rows.Row at = a; int n = 1; used.add(a);
                for (Rows.Row r : near) { long g = days(at.day, r.day); if (r != a && g >= 26 && g <= 36) { at = r; n++; used.add(r); } }
                if (n < 3 || near.size() > n + 1) continue;
                String due = plus(a.day, 1, Integer.parseInt(a.day.substring(8)));
                out.add(new JSONObject().put("name", a.payee).put("paise", a.paise).put("due", due).put("account", a.account).put("src", "seen").put("key", "seen|" + x.getKey() + "|" + a.paise / 100));
            }
        }
        return out;
    }
    private Bills() {}
}
