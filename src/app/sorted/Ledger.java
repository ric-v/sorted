package app.sorted;

import java.util.*;
import org.json.*;

/** All captured payments and settings. Plain Java plus org.json, so it can be tested without a phone. */
public final class Ledger {
    static final long MIN = 60000L;
    public final JSONObject d;

    public Ledger(String json) throws JSONException {
        d = json == null || json.isEmpty() ? new JSONObject() : new JSONObject(json);
        for (String k : new String[]{"sources", "payees", "hidden", "stats", "learn", "hedits", "hrules", "hruleAt", "limits", "sorted", "remind", "warned", "balances", "billsOff", "billsPaid", "sms", "receipts", "home", "exact", "prefs", "salary", "nudged"}) if (!d.has(k)) d.put(k, new JSONObject());
        if (!d.has("entries")) d.put("entries", new JSONArray());
        for (String k : new String[]{"bills", "myBills", "cats"}) if (!d.has(k)) d.put(k, new JSONArray());
        JSONObject rm = d.getJSONObject("remind");
        if (!rm.has("bills")) rm.put("bills", true).put("ask", true).put("limits", true);
        for (String k : new String[]{"week", "payday", "shared"}) if (!rm.has(k)) rm.put(k, true);
        if (!rm.has("newBill")) rm.put("newBill", true);
        if (!rm.has("on")) rm.put("on", true).put("h", 22).put("m", 0);
        // Older ledgers have no change times.
        long now = System.currentTimeMillis(); JSONArray es = d.getJSONArray("entries");
        for (int i = 0; i < es.length(); i++) if (!es.getJSONObject(i).has("ut")) touch(es.getJSONObject(i), now, 0);
        JSONObject he = d.getJSONObject("hedits"), hr = d.getJSONObject("hrules"), ha = d.getJSONObject("hruleAt");
        for (Iterator<String> i = he.keys(); i.hasNext();) { JSONObject e = he.getJSONObject(i.next()); if (!e.has("ut")) touch(e, now, 0); }
        for (Iterator<String> i = hr.keys(); i.hasNext();) { String k = i.next(); if (!ha.has(k)) ha.put(k, now / 1000 * 1000); }
    }

    /** Stamps a change with a time in whole seconds, always later than the version it replaces. */
    static void touch(JSONObject e, long now, long after) throws JSONException { e.put("ut", Math.max(now / 1000 * 1000, Math.max(e.optLong("ut"), after) + 1000)); }

    public boolean watches(String pkg) { return d.optJSONObject("sources").has(pkg); }

    private static final java.util.regex.Pattern OTHER = java.util.regex.Pattern.compile("[^a-z0-9@]+");
    static String key(String s) { return OTHER.matcher(s.toLowerCase(Locale.ROOT)).replaceAll(" ").trim(); }

    /** Card bills announced since this was last emptied, to tell about. */
    public final List<JSONObject> fresh = new ArrayList<JSONObject>();

    /** The payment the last add() made or changed. */
    public String touched = "";

    /** Money that left one of your accounts and reached another within the hour is a transfer, not spending and income. */
    private void pair(JSONObject e) throws JSONException {
        JSONArray es = d.getJSONArray("entries"); String a = e.optString("account");
        if (a.isEmpty() || e.optBoolean("edited")) return;
        for (int i = 0; i < es.length(); i++) {
            JSONObject o = es.getJSONObject(i); String b = o.optString("account");
            if (o == e || o.optBoolean("edited") || o.optBoolean("manual") || o.optString("status").equals("ignored") || o.getLong("paise") != e.getLong("paise") || o.getBoolean("out") == e.getBoolean("out") || b.isEmpty() || b.equals(a) || Math.abs(o.getLong("at") - e.getLong("at")) > 60 * MIN) continue;
            JSONObject in = e.getBoolean("out") ? o : e, from = in == e ? o : e;
            if (!in.optString("category").equals("Money in") || a.contains("card") || b.contains("card") || !from.optBoolean("spending")) continue;
            for (JSONObject x : new JSONObject[]{o, e}) { x.put("category", "Own transfer").put("spending", false); touch(x, Math.max(o.getLong("at"), e.getLong("at")), 0); }
            return;
        }
    }

    /** Adds one alert. Returns true when the ledger changed. */
    public boolean add(String pkg, Parser.Result r, long when) throws JSONException {
        if (r.kind == Parser.DROP) return false;
        String h = Integer.toHexString((r.text + "|" + r.paise).hashCode());
        JSONArray es = d.getJSONArray("entries");
        JSONObject match = null;
        long best = Long.MAX_VALUE;
        for (int i = es.length() - 1; i >= 0; i--) {
            JSONObject e = es.getJSONObject(i);
            if (e.optBoolean("manual") || e.getLong("paise") != r.paise) continue;
            long gap = Math.abs(e.getLong("at") - when);
            boolean samePkg = false;
            JSONArray src = e.getJSONArray("src");
            for (int j = 0; j < src.length(); j++) {
                JSONObject s = src.getJSONObject(j);
                if (!s.getString("p").equals(pkg)) continue;
                samePkg = true;
                // The same alert shown again, by a refresh or after a restart.
                if (s.getString("h").equals(h) && (s.getLong("w") == when || Math.abs(s.getLong("w") - when) < 2 * MIN)) return false;
            }
            if (e.getBoolean("out") != r.out || best < 0) continue;
            String ref = e.optString("ref"), acct = e.optString("account");
            boolean bothRef = !ref.isEmpty() && !r.ref.isEmpty();
            if (bothRef) { if (ref.equals(r.ref)) { match = e; best = -1; } continue; }
            boolean acctClash = !acct.isEmpty() && !r.account.isEmpty() && !acct.equals(r.account);
            // The same payment told by a second app, such as the bank app and an SMS.
            if (!samePkg && gap <= 15 * MIN && gap < best && !acctClash && !differentNames(e.optString("payee"), r.payee)) { match = e; best = gap; }
        }
        JSONObject s = new JSONObject().put("p", pkg).put("h", h).put("w", when);
        if (match != null) {
            match.getJSONArray("src").put(s);
            if (match.optString("ref").isEmpty()) match.put("ref", r.ref);
            if (match.optString("account").isEmpty()) match.put("account", r.account);
            if (match.optString("payee").isEmpty()) match.put("payee", r.payee);
            if (r.kind == Parser.PAYMENT && match.optString("status").equals("unsure")) match.put("status", "ok");
            if (!r.spending && !match.optBoolean("edited")) { match.put("spending", false); match.put("category", r.category); }
            if (match.optString("category").isEmpty()) match.put("category", guess(match.optString("payee"), r.category));
            touch(match, when, 0); touched = match.getString("id"); pair(match);
            return true;
        }
        JSONObject e = new JSONObject().put("id", id()).put("at", when).put("paise", r.paise).put("out", r.out)
            .put("payee", r.payee).put("account", r.account).put("ref", r.ref).put("spending", r.spending)
            .put("category", r.spending ? guess(r.payee, r.category) : r.category)
            .put("status", r.kind == Parser.UNSURE ? "unsure" : "ok").put("text", r.text).put("note", "")
            .put("src", new JSONArray().put(s));
        touch(e, when, 0);
        es.put(e); touched = e.getString("id"); pair(e);
        return true;
    }

    /** True when both alerts name someone and share no word. A UPI address can look nothing like the name, so it never counts as different. */
    static boolean differentNames(String a, String b) {
        if (a.isEmpty() || b.isEmpty() || a.indexOf('@') >= 0 || b.indexOf('@') >= 0) return false;
        List<String> x = Arrays.asList(key(a).split(" "));
        for (String w : key(b).split(" ")) if (w.length() > 2 && x.contains(w)) return false;
        return true;
    }

    /** What you chose for this payee before wins over the built-in guess. */
    public String guess(String payee, String builtin) {
        if (key(payee).isEmpty()) return builtin;
        String c = d.optJSONObject("payees").optString(key(payee));
        if (c.isEmpty()) c = d.optJSONObject("learn").optString(key(payee));
        if (!c.isEmpty()) return c;
        // A name like one you have tagged. "exact" holds the names whose lookalikes were undone.
        String n = Similar.name(payee); JSONObject ps = d.optJSONObject("payees"), ex = d.optJSONObject("exact");
        if (!n.isEmpty()) for (Iterator<String> i = ps.keys(); i.hasNext();) { String k = i.next(); if (!ex.has(k) && Similar.spreads(ps.optString(k)) && Similar.like(n, Similar.name(k))) return ps.optString(k); }
        return builtin;
    }

    static String id() { return UUID.randomUUID().toString().substring(0, 12).replace("-", ""); }

    public String addManual(JSONObject in, long now) throws JSONException {
        long paise = Math.round(in.getDouble("amount") * 100);
        if (paise <= 0) throw new JSONException("amount");
        String id = id();
        JSONObject e = new JSONObject(); touch(e, now, 0);
        d.getJSONArray("entries").put(e.put("id", id).put("at", in.optLong("at", now)).put("paise", paise).put("out", true)
            .put("payee", in.optString("payee")).put("account", in.optString("account", "Cash")).put("ref", "").put("spending", true)
            .put("category", in.optString("category")).put("status", "ok").put("text", "").put("note", in.optString("note"))
            .put("manual", true).put("src", new JSONArray()).put("tags", in.optString("tags")));
        if (in.optJSONArray("split") != null) e.put("split", in.getJSONArray("split"));
        return id;
    }

    /** Applies an edit from the app. Only these fields can change. */
    public void edit(String id, JSONObject ch, boolean remember, long now) throws JSONException {
        if (id.startsWith("h:")) { editHistory(id, ch, remember, now); return; }
        JSONArray es = d.getJSONArray("entries");
        for (int i = 0; i < es.length(); i++) {
            JSONObject e = es.getJSONObject(i);
            if (!e.getString("id").equals(id)) continue;
            String old = e.optString("category");
            if (ch.has("category") && !old.isEmpty() && !e.has("first") && !old.equals(ch.getString("category"))) e.put("first", old);
            for (String k : new String[]{"payee", "account", "category", "note", "status", "tags"}) if (ch.has(k)) e.put(k, ch.getString(k));
            if (ch.has("split")) e.put("split", ch.getJSONArray("split"));
            if (ch.has("spending")) e.put("spending", ch.getBoolean("spending"));
            e.put("edited", true); touch(e, now, 0);
            String pk = key(e.optString("payee")), cat = e.optString("category");
            if (remember && !pk.isEmpty() && !cat.isEmpty() && e.getBoolean("spending")) {
                d.getJSONObject("payees").put(pk, cat);
                for (int j = 0; j < es.length(); j++) {
                    JSONObject o = es.getJSONObject(j);
                    if (o.getBoolean("spending") && o.optString("category").isEmpty() && key(o.optString("payee")).equals(pk)) { o.put("category", cat); touch(o, now, 0); }
                }
            }
            return;
        }
    }

    /** A statement row stays as imported. The change is kept beside it, so a newer import does not lose it. */
    private void editHistory(String id, JSONObject ch, boolean remember, long now) throws JSONException {
        JSONObject e = new JSONObject();
        for (String k : new String[]{"d", "payee", "account", "category", "note", "from"}) e.put(k, ch.optString(k));
        e.put("paise", ch.getLong("paise")).put("out", ch.getBoolean("out"));
        if (ch.has("tags")) e.put("tags", ch.getString("tags"));
        if (ch.has("split")) e.put("split", ch.getJSONArray("split"));
        touch(e, now, ch.optLong("u"));
        d.getJSONObject("hedits").put(id, e);
        String pk = key(ch.optString("was")), cat = ch.optString("category");
        if (remember && !pk.isEmpty() && !cat.isEmpty()) {
            d.getJSONObject("hrules").put(pk + "|" + ch.optString("from"), cat);
            d.getJSONObject("hruleAt").put(pk + "|" + ch.optString("from"), e.getLong("ut"));
            if (ch.getBoolean("out")) d.getJSONObject("payees").put(pk, cat);
        }
    }

    /** A monthly limit you set for a budget line. It reaches the shared file with the next save. */
    public void limit(JSONObject ch, long now) throws JSONException {
        double v = ch.getDouble("limit"); String line = ch.getString("category");
        if (line.isEmpty() || Double.isNaN(v) || Math.abs(v) > 1e9) throw new JSONException("limit");
        JSONObject x = new JSONObject().put("limit", Math.round(v * 100) / 100.0).put("now", Math.round(ch.optDouble("now", 0) * 100) / 100.0);
        JSONObject old = d.getJSONObject("limits").optJSONObject(line);
        touch(x, now, Math.max(ch.optLong("u"), old == null ? 0 : old.optLong("ut")));
        d.getJSONObject("limits").put(line, x);
    }

    /** A choice made on the planning pages. A null value clears it. */
    public void pref(String id, JSONObject in, long now) throws JSONException {
        if (id.isEmpty() || id.length() > 80 || in.toString().length() > 2000) throw new JSONException("choice");
        JSONObject p = d.getJSONObject("prefs"), x = p.optJSONObject(id); if (x == null) x = new JSONObject();
        x.put("value", in.isNull("value") ? JSONObject.NULL : in.get("value")); touch(x, now, 0); p.put(id, x);
    }

    static final String LOOSE = "Other day-to-day";

    /** Marks a payment as looked at, so that one kept as day-to-day does not come up for review again. */
    public void sorted(String id, long now) throws JSONException {
        JSONObject s = d.getJSONObject("sorted"); s.put(id, now);
        List<String> old = new ArrayList<String>();
        for (Iterator<String> i = s.keys(); i.hasNext();) { String k = i.next(); if (now - s.getLong(k) > 60 * 86400000L) old.add(k); }
        for (String k : old) s.remove(k);
    }

    /** What the reminder says about the day: how much was spent, and how many payments need a look. Until 4 in the morning it is still the day before. */
    public long[] day(long now, TimeZone tz) throws JSONException {
        Calendar c = Calendar.getInstance(tz); c.setTimeInMillis(now - 4 * 3600000L);
        c.set(Calendar.HOUR_OF_DAY, 0); c.set(Calendar.MINUTE, 0); c.set(Calendar.SECOND, 0); c.set(Calendar.MILLISECOND, 0);
        long from = c.getTimeInMillis(); c.add(Calendar.DAY_OF_MONTH, 1); long to = c.getTimeInMillis(), spent = 0, look = 0;
        JSONArray es = d.getJSONArray("entries");
        for (int i = 0; i < es.length(); i++) {
            JSONObject e = es.getJSONObject(i); long at = e.getLong("at");
            if (at < from || at >= to || e.optString("status").equals("ignored")) continue;
            if (e.optBoolean("spending") && e.getBoolean("out") && e.optString("status").equals("ok")) spent += e.getLong("paise");
            if (needs(e) || loose(e)) look++;
        }
        return new long[]{spent, look};
    }
    boolean loose(JSONObject e) throws JSONException {
        return e.optBoolean("spending") && e.optString("category").equals(LOOSE) && !d.getJSONObject("sorted").has(e.getString("id")) && !d.getJSONObject("payees").optString(key(e.optString("payee"))).equals(LOOSE);
    }

    /** The next time the clock shows this hour and minute. */
    public static long next(long now, int h, int m, TimeZone tz) {
        Calendar c = Calendar.getInstance(tz); c.setTimeInMillis(now);
        c.set(Calendar.HOUR_OF_DAY, h); c.set(Calendar.MINUTE, m); c.set(Calendar.SECOND, 0); c.set(Calendar.MILLISECOND, 0);
        if (c.getTimeInMillis() <= now) c.add(Calendar.DAY_OF_MONTH, 1);
        return c.getTimeInMillis();
    }

    /** Checks an imported history file and takes over what it teaches about payees. */
    public void history(JSONObject h, long now) throws JSONException {
        if (h.getInt("v") < 1 || h.getInt("v") > 2 || h.getJSONArray("rows").length() == 0) throw new JSONException("not a history file");
        d.put("learn", h.getJSONObject("learn")).put("histAt", now); names(h);
        JSONArray rows = h.getJSONArray("rows");
        for (int i = rows.length() - 1; i >= 0; i--) if (rows.getJSONArray(i).getString(5).equals("Salary") && rows.getJSONArray(i).getLong(4) > 1000000) { d.put("salary", new JSONObject().put("account", rows.getJSONArray(i).getString(2)).put("paise", rows.getJSONArray(i).getLong(4))); break; }
        JSONArray es = d.getJSONArray("entries");
        for (int i = 0; i < es.length(); i++) {
            JSONObject e = es.getJSONObject(i);
            if (e.getBoolean("spending") && e.optString("category").isEmpty() && !guess(e.optString("payee"), "").isEmpty()) { e.put("category", guess(e.optString("payee"), "")); if (now > 0) touch(e, now, 0); }
        }
    }

    /** Keeps the account names of the file, for the alerts that come in next. */
    void names(JSONObject h) throws JSONException {
        JSONArray a = h.optJSONObject("more") == null ? null : h.getJSONObject("more").optJSONArray("accounts"), out = new JSONArray();
        for (int i = 0; a != null && i < a.length(); i++) out.put(a.getJSONObject(i).getString("name"));
        d.put("accounts", out);
    }
    /** Empty until a file is loaded. */
    List<String> accounts() {
        JSONArray a = d.optJSONArray("accounts"); List<String> out = new ArrayList<String>();
        for (int i = 0; a != null && i < a.length(); i++) out.add(a.optString(i));
        return out;
    }

    static boolean needs(JSONObject e) {
        String st = e.optString("status");
        if (st.equals("ignored")) return false;
        if (st.equals("unsure")) return true;
        return e.optBoolean("spending") && (e.optString("category").isEmpty() || e.optString("payee").isEmpty() || e.optString("account").isEmpty());
    }

    public static String missing(JSONObject e) {
        if (!needs(e)) return "";
        StringBuilder m = new StringBuilder();
        if (e.optString("status").equals("unsure")) m.append("is this a payment; ");
        for (String k : new String[]{"payee", "category", "account"}) if (e.optString(k).isEmpty()) m.append(k).append("; ");
        return m.toString().replaceAll("; $", "");
    }
}
