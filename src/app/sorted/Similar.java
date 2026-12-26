package app.sorted;

import java.util.*;
import java.util.regex.*;
import org.json.*;

/** Gives the category of one payment to the uncategorised ones that look like it. Payments you have sorted are never changed. */
public final class Similar {
    // Names that many different payments share, so they say nothing about what a payment was for.
    private static final Pattern SHARED = Pattern.compile("upi|upi payment|payment|transfer|imps|neft|cash|atm|paytm|phonepe|gpay|google pay|bharatpe|razorpay|payu|cashfree|ezetap|pinelabs|(hdfc|icici|axis|kotak|idfc|yes|sbi|federal)( first)?( bank)?|kerala|karnataka|maharashtra|telangana|bangalore|bengaluru|mumbai|chennai|hyderabad|money sent|unknown");
    private static final Pattern NOISE = Pattern.compile("\\b(mr|mrs|ms|dr|pvt|private|ltd|limited|llp|india)\\b");

    /** The part of a payee's name that identifies it, or an empty text when nothing does. */
    public static String name(String payee) {
        int at = payee.indexOf('@'); String k = Ledger.key(at > 0 && payee.trim().indexOf(' ') < 0 ? payee.substring(0, at) : payee), s = NOISE.matcher(k).replaceAll(" ").replaceAll(" +", " ").trim();
        return SHARED.matcher(k).matches() || SHARED.matcher(s).matches() || s.replace(" ", "").length() < 3 ? "" : s;
    }
    /** Statements cut names short, so a long name also fits one that starts with it. Short ones must be equal: Swiggy is not Swiggy Instamart. */
    public static boolean like(String a, String b) {
        if (a.isEmpty() || b.isEmpty()) return false;
        if (a.replace(" ", "").equals(b.replace(" ", ""))) return true;
        String s = a.length() < b.length() ? a : b, l = s == a ? b : a;
        return s.length() >= 13 && l.startsWith(s);
    }
    /** One-off payments are single by nature, so they are not passed on. */
    static boolean spreads(String cat) { return !cat.isEmpty() && !cat.equals(Ledger.LOOSE) && !Portable.group(cat).equals("one_off"); }

    /** Call after the payment itself has its category. Returns how many others were changed. What was done is kept in "auto" for the count, the list and the undo. */
    public static int apply(JSONObject hist, Ledger l, JSONObject dup, String id, long now, TimeZone tz) throws JSONException {
        l.d.remove("auto");
        List<Rows.Row> rows = Rows.all(hist, l, dup, tz); Rows.Row base = null; String real = dup.optString(id, id); if (real.startsWith("h:")) real = real.substring(2);
        for (Rows.Row r : rows) if (r.id.equals(real)) base = r;
        if (base == null || !base.out || !spreads(base.category)) return 0;
        String cat = base.category, n = name(base.payee), was = name(base.was); if (n.isEmpty() && was.isEmpty()) return 0;
        JSONObject sorted = l.d.getJSONObject("sorted"), payees = l.d.getJSONObject("payees");
        JSONArray done = new JSONArray();
        Map<String, JSONArray> raw = new HashMap<String, JSONArray>(); JSONArray h = hist == null ? null : hist.optJSONArray("rows");
        for (int i = 0; h != null && i < h.length(); i++) raw.put(h.getJSONArray(i).getString(0), h.getJSONArray(i));
        Map<String, String> alert = new HashMap<String, String>(); for (Iterator<String> i = dup.keys(); i.hasNext();) { String k = i.next(); alert.put(dup.getString(k), k); }
        Map<String, JSONObject> es = new HashMap<String, JSONObject>(); for (int i = 0; i < l.d.getJSONArray("entries").length(); i++) { JSONObject e = l.d.getJSONArray("entries").getJSONObject(i); es.put(e.getString("id"), e); }
        for (Rows.Row r : rows) {
            if (r == base || !r.out || !(r.category.isEmpty() || r.category.equals(Ledger.LOOSE))) continue;
            String rid = r.hist ? "h:" + r.id : r.id;
            if (sorted.has(rid) || alert.containsKey(r.id) && sorted.has(alert.get(r.id)) || payees.optString(Ledger.key(r.payee)).equals(Ledger.LOOSE)) continue;
            if (!r.hist && !es.get(r.id).optBoolean("spending")) continue;
            String m = name(r.payee), o = name(r.was); if (!like(m, n) && !like(o, n) && !like(m, was) && !like(o, was)) continue;
            put(l, raw.get(r.id), rid, cat, now); done.put(new JSONArray().put(rid).put(r.category));
        }
        // New payments like it follow too, in guess().
        String pk = Ledger.key(base.payee); payees.put(pk, cat);
        l.d.getJSONObject("exact").remove(pk);
        if (done.length() > 0) l.d.put("auto", new JSONObject().put("of", id).put("payee", base.payee).put("cat", cat).put("items", done).put("at", now));
        return done.length();
    }

    private static void put(Ledger l, JSONArray a, String id, String cat, long now) throws JSONException {
        if (!id.startsWith("h:")) { l.edit(id, new JSONObject().put("category", cat), false, now); return; }
        JSONObject m = a.optJSONObject(6), x = l.d.getJSONObject("hedits").optJSONObject(id), e; if (m == null) m = new JSONObject();
        String from = m.optString("o").isEmpty() ? a.getString(5) : m.getString("o");
        if (x != null && x.optLong("ut") > m.optLong("u")) e = new JSONObject(x.toString());
        else {
            e = new JSONObject().put("payee", a.getString(3)).put("note", m.optString("n"));
            if (m.has("g")) e.put("tags", m.getString("g")); if (m.has("w")) e.put("split", m.getJSONArray("w"));
        }
        l.edit(id, e.put("d", a.getString(1)).put("account", a.getString(2)).put("was", a.getString(3)).put("paise", Math.abs(a.getLong(4))).put("out", a.getLong(4) < 0).put("from", from).put("u", m.optLong("u")).put("category", cat), false, now);
    }

    /** Puts the last lot back as it was, unless a payment was changed again since. The one you tagged keeps its category. */
    public static void undo(JSONObject hist, Ledger l, JSONObject dup, long now, TimeZone tz) throws JSONException {
        JSONObject a = l.d.optJSONObject("auto"); if (a == null) return;
        Map<String, String> old = new HashMap<String, String>(); JSONArray it = a.getJSONArray("items"); for (int i = 0; i < it.length(); i++) old.put(it.getJSONArray(i).getString(0), it.getJSONArray(i).getString(1));
        Map<String, JSONArray> raw = new HashMap<String, JSONArray>(); JSONArray h = hist == null ? null : hist.optJSONArray("rows");
        for (int i = 0; h != null && i < h.length(); i++) raw.put(h.getJSONArray(i).getString(0), h.getJSONArray(i));
        for (Rows.Row r : Rows.all(hist, l, dup, tz)) { String id = r.hist ? "h:" + r.id : r.id; if (old.containsKey(id) && r.category.equals(a.getString("cat"))) put(l, raw.get(r.id), id, old.get(id), now); }
        l.d.getJSONObject("exact").put(Ledger.key(a.getString("payee")), true); l.d.remove("auto");
    }
    private Similar() {}
}
