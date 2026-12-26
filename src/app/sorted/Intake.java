package app.sorted;

import java.util.TimeZone;
import org.json.*;

/** What one alert or bank SMS changes in the ledger: a payment, a bill that is due, a balance. Plain Java, so it can be tested without a phone. */
public final class Intake {
    public static final int NONE = 0, PAYMENT = 1, OTHER = 2;

    /** @param through the last statement day of each account, to leave out older messages when past SMS are read. Null for a new message. */
    public static int into(Ledger l, String pkg, boolean bank, String label, String title, String body, long when, TimeZone tz, JSONObject through) throws JSONException {
        Parser.Result r = Parser.parse(bank, label, title, body, l.accounts());
        // Nothing of a login code or of a message that is not from a bank is looked at any further.
        if (r.kind == Parser.DROP && (r.why.equals("code") || r.why.equals("not a bank message"))) { if (through == null) count(l, r.why.equals("code") ? "codes" : "skipped"); return NONE; }
        String t = Parser.clean(title), account = r.kind == Parser.DROP ? Parser.account(t.isEmpty() ? Parser.clean(body) : t + "\n" + Parser.clean(body), bank ? label : "", l.accounts()) : r.account;
        int got = NONE;
        if (r.kind == Parser.DROP) {
            JSONObject b = Bills.read(title, body, account, when, tz);
            if (b != null && Bills.keep(l, b)) { got = OTHER; if (b.getString("src").equals("card") && Math.abs(System.currentTimeMillis() - when) < 86400000L) l.fresh.add(b); }
        } else if (through == null || r.account.isEmpty() || Bills.day(when, tz).compareTo(through.optString(r.account)) > 0) {
            // The salary is money into the usual account that is at least 70% of the last one.
            JSONObject sal = l.d.getJSONObject("salary");
            if (r.kind == Parser.PAYMENT && !r.out && r.category.equals("Money in") && sal.has("paise") && r.account.equals(sal.getString("account")) && r.paise * 10 >= sal.getLong("paise") * 7) r.category = "Salary";
            if (l.add(pkg, r, when)) got = PAYMENT;
        }
        long bal = account.isEmpty() ? -1 : Parser.balance(body, account.contains("card"));
        JSONObject have = l.d.getJSONObject("balances").optJSONObject(account);
        if (bal >= 0 && (have == null || have.getLong("at") < when)) { l.d.getJSONObject("balances").put(account, new JSONObject().put("paise", bal).put("at", when)); if (got == NONE) got = OTHER; }
        if (got == NONE && r.kind == Parser.DROP && through == null) count(l, "skipped");
        return got;
    }
    /** Only counts are kept for what is dropped, never the text. */
    private static void count(Ledger l, String k) throws JSONException { JSONObject s = l.d.getJSONObject("stats"); s.put(k, s.optInt(k) + 1); }
    private Intake() {}
}
