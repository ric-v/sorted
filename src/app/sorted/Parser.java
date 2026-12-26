package app.sorted;

import java.util.*;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Reads one alert. Plain Java, so it can be tested without a phone. */
public final class Parser {
    public static final int DROP = 0, PAYMENT = 1, UNSURE = 2;

    public static final class Result {
        public int kind = DROP;
        public String why = "";
        public boolean out = true;
        public long paise;
        public String payee = "", account = "", ref = "", category = "", text = "";
        /** False for own transfers, card bill payments and money received. */
        public boolean spending = true;
    }

    private static final int CI = Pattern.CASE_INSENSITIVE;
    private static Pattern p(String s) { return Pattern.compile(s, CI); }

    // Login codes. A match is dropped before anything is kept.
    private static final Pattern OTP = p("\\bO\\.?T\\.?P\\b|one[- ]?time[- ]?(pass|pin|code)|verification code|security code|login code|passcode|\\b(code|password|pin) (is|:)|\\bis (your|the) .{0,30}(code|password|pin)\\b|(do not|don't|never) share (this|the|your) (code|pin|password)");
    private static final Pattern CODE_ONLY = p("\\bcode\\b.{0,20}\\b\\d{4,8}\\b|\\b\\d{4,8}\\b.{0,20}\\bcode\\b");
    private static final String NUM = "([0-9][0-9,]*(?:\\.[0-9]{1,2})?)";
    private static final Pattern AMT = p("(?:\\bRs\\.?|\\bINR|₹)\\s*" + NUM + "|\\b" + NUM + "\\s*(?:INR|rupees)\\b");
    private static final Pattern BALANCE = p("(bal(ance)?|limit|lmt|avl|avbl|available|outstanding|total due|o/s)\\W*(is|of|:)?\\W*$");

    private static final Pattern NOT_DONE = p("\\bdeclined\\b|\\bfailed\\b|unsuccessful|not successful|could not be|couldn't|has requested|requested (money|rs|inr|₹)|collect request|payment request|\\bwill be (auto[- ]?)?(debited|deducted|charged)|\\bto be debited|\\bis due\\b|due (on|date|by)|\\bdue:|overdue|statement (is|for|has)|bill (is )?generated|minimum (amount|due)|min(imum)? amt|upcoming|scheduled|reminder|mandate (is |has been )?(created|registered|set)|autopay (is |has been )?(set|created|registered)");
    private static final Pattern PROMO = p("\\b(offer|win|flat|upto|up to|get|earn|save|apply now|pre-?approved|eligible|discount|coupon|voucher|click here|t&c|invest now|hurry|limited period)\\b");
    private static final Pattern OUT = p("\\b(debited|spent|sent|paid|withdrawn|deducted|charged|purchase[d]?|dr\\.?)\\b|\\bdebit (of|for|alert)\\b|\\b(txn|transaction|payment) (of|for)\\b");
    private static final Pattern IN = p("\\b(credited|received|refund(ed)?|reversed|reversal|deposited|cashback of)\\b|\\bcredit (of|alert)\\b|\\bpaid you\\b|\\bsent you\\b");
    private static final Pattern TO_ME = p("\\byour?\\b.{0,60}\\bcredited\\b|\\bcredited (to|in) (your|a/c|ac|acct|account)|\\breceived\\b|\\brefund|\\breversed\\b|\\breversal\\b|\\bpaid you\\b|\\bsent you\\b|\\bcredit (of|alert)\\b|\\bdeposited\\b");
    private static final Pattern STRONG_OUT = p("\\b(debited|spent|withdrawn|deducted|charged)\\b|^\\W*sent (rs|inr|₹)|\\bsent (rs|inr|₹)|\\byou(?:'ve| have)? (paid|sent)\\b|\\bpaid (rs|inr|₹)");
    private static final Pattern MAYBE = p("\\b(txn|transaction|payment|a/c|acct|upi|card)\\b");

    private static final Pattern BANK = p("kotak|hdfc|icici|idfc|yes ?bank|yesbnk|scapia|federal|fedbnk|canara|canbnk|\\bsbi\\b|axis");
    private static final Pattern ACCT_MASK = p("(a/?c|acct?|account|card|ending)\\.?\\s*(no\\.?|number|with|in|ending)?\\s*[xX*.]*\\s*\\d{3,4}\\b");
    private static final Pattern CARD_BILL = p("payment .{0,60}(received|credited).{0,60}(credit )?card|received .{0,60}towards your .{0,40}card|(credit )?card (bill )?payment|bill ?payment|cred\\.?club|\\bcred club|card bill");
    private static final Pattern OWN = p("own account|self transfer|sweep|to self\\b");
    private static final Pattern INVEST = p("zerodha|indian clearing|indmoney|bse ?star|groww|mutual fund|\\bnach.{0,20}(mf|sip)\\b|\\bsip\\b");
    private static final Pattern REF = p("(?:ref(?:erence)?|rrn|utr|txn id|transaction id|upi)\\.?\\s*(?:no|id|number)?\\.?\\s*[:\\-#]?\\s*(\\d{9,16})");

    private static final String END = "(?=\\s+(?:on|via|using|from|for|dated|ref|upi|avl|avbl|bal|not|if|at \\d|is|was|has|credited|successfully|towards)\\b|\\s*[.;,(\\n]|\\s*-\\s|\\s*$)";
    private static final Pattern[] PAYEE_OUT = {
        p(";\\s*([^;\\n]{2,50}?)\\s+credited\\b"),
        p("\\b(?:paid|sent|debited|transferred|payment|trf|transfer)\\b[^\\n]{0,90}?\\bto\\s+(?!your\\b|a/c|ac\\b)([^\\n]{2,60}?)" + END),
        p("(?:^|\\n)\\s*to\\s+([^\\n]{2,60}?)" + END),
        p("\\bat\\s+(?!\\d)([^\\n]{2,60}?)" + END),
        p("\\bcard\\b[^\\n]{0,24}?\\bon\\s+\\d[\\w\\-/]+\\s+(?:on|at)\\s+([^\\n]{2,60}?)" + END),
        p("\\bcard\\s*[xX*]*\\d{3,4}\\s+@\\s*([^\\n]{2,60}?)(?=\\s+\\d|" + END + ")"),
        p("\\btowards\\s+([^\\n]{2,60}?)" + END),
        p("\\bto\\s+(?!your\\b|a/c|ac\\b|block|report|\\d)([^\\n]{2,60}?)" + END),
    };
    private static final Pattern[] PAYEE_IN = {
        p("^\\s*([^\\n]{2,50}?)\\s+(?:paid|sent) you\\b"),
        p("\\bfrom\\s+(?!your\\b)([^\\n]{2,60}?)" + END),
        p("\\bby\\s+(?!your\\b)([^\\n]{2,60}?)" + END),
    };

    private static final List<String> NONE = Collections.<String>emptyList();

    public static boolean isLoginCode(String s) {
        return OTP.matcher(s).find() || (!AMT.matcher(s).find() && CODE_ONLY.matcher(s).find());
    }

    /**
     * @param bankApp true when the alert comes from a bank or payment app, false for shared apps such as SMS and email
     */
    public static Result parse(boolean bankApp, String appLabel, String title, String body) { return parse(bankApp, appLabel, title, body, NONE); }
    /** @param known the account names in finance.json, so that a payment gets the name used there */
    public static Result parse(boolean bankApp, String appLabel, String title, String body, List<String> known) {
        Result r = new Result();
        title = clean(title); body = clean(body); appLabel = clean(appLabel);
        String all = title.isEmpty() ? body : title + "\n" + body;
        if (all.length() > 4000) all = all.substring(0, 4000);
        if (body.length() > 4000) body = body.substring(0, 4000);
        if (isLoginCode(all)) { r.why = "code"; return r; }
        if (!bankApp && !(BANK.matcher(all).find() && (ACCT_MASK.matcher(all).find() || STRONG_OUT.matcher(all).find()))) { r.why = "not a bank message"; return r; }

        long amt = amount(body);
        if (amt <= 0) amt = amount(title);
        if (amt <= 0) { r.why = "no amount"; return r; }
        if (NOT_DONE.matcher(all).find()) { r.why = "not a completed payment"; return r; }
        boolean strong = STRONG_OUT.matcher(all).find(), toMe = TO_ME.matcher(all).find();
        boolean out = OUT.matcher(all).find(), in = IN.matcher(all).find();
        if (!strong && !toMe && PROMO.matcher(all).find()) { r.why = "promotion"; return r; }
        r.paise = amt;
        r.text = mask(all);
        r.ref = first(REF, all);
        r.account = account(all, bankApp ? appLabel : "", known);
        if (!out && !in) {
            if (!MAYBE.matcher(all).find()) { r.why = "no payment words"; r.text = ""; return r; }
            r.kind = UNSURE; r.payee = payee(PAYEE_OUT, body); r.category = category(r.payee + " " + all); return r;
        }
        r.kind = PAYMENT;
        // "Your a/c debited for Rs 240; SWIGGY credited" is money out: the strong outgoing word wins unless it is a refund.
        boolean refund = Pattern.compile("refund|revers", CI).matcher(all).find();
        r.out = !(refund || (toMe && !strong) || (in && !out));
        r.payee = payee(r.out ? PAYEE_OUT : PAYEE_IN, body);
        if (r.payee.isEmpty() && !title.isEmpty()) r.payee = payee(r.out ? PAYEE_OUT : PAYEE_IN, title);
        if (CARD_BILL.matcher(all).find()) { r.spending = false; r.category = "Card bill"; }
        else if (OWN.matcher(all).find()) { r.spending = false; r.category = "Own transfer"; }
        else if (INVEST.matcher(r.payee).find()) { r.spending = false; r.category = "Investment"; }
        else if (!r.out) { r.spending = false; r.category = "Money in"; }
        else r.category = category(r.payee);
        return r;
    }

    /** A bank's sender name, such as AX-KOTAKB-S. Phone numbers and advertising senders (ending in -P) never match, so their messages are not opened. */
    public static boolean bankSender(String from) {
        return from != null && !from.matches(".*[+]?\\d{7,}.*") && !from.toUpperCase(java.util.Locale.ROOT).endsWith("-P") && BANK.matcher(from).find();
    }

    private static final Pattern BAL = p("\\b(?:avl|avbl|avail(?:able)?|clear|closing|current|updated|a/c|net|total)?\\.? ?bal(?:ance)?\\b[^0-9\\n₹]{0,40}?(?:Rs\\.?|INR|₹)\\s*" + NUM);
    private static final Pattern LIMIT = p("\\b(?:avl|avbl|avail(?:able)?)\\.? ?(?:credit )?(?:limit|lmt|lt)\\b[^0-9\\n₹]{0,30}?(?:Rs\\.?|INR|₹)\\s*" + NUM);
    /** The balance of a bank account, or the limit left on a card, in paise. -1 when the message has none. */
    public static long balance(String body, boolean card) {
        Matcher m = (card ? LIMIT : BAL).matcher(clean(body));
        return m.find() ? Math.round(Double.parseDouble(m.group(1).replace(",", "")) * 100) : -1;
    }

    static String clean(String s) {
        if (s == null) return "";
        return s.replaceAll("[\\u200B-\\u200F\\u202A-\\u202E\\u2060-\\u2069\\uFEFF]", "").replace('\u00A0', ' ').replaceAll("[ \\t\\r]+", " ").replaceAll(" ?\\n ?", "\n").trim();
    }

    /** First amount that is not a balance or a limit. */
    static long amount(String s) {
        Matcher m = AMT.matcher(s);
        while (m.find()) {
            String before = s.substring(Math.max(0, m.start() - 28), m.start());
            if (BALANCE.matcher(before).find()) continue;
            String n = m.group(1) != null ? m.group(1) : m.group(2);
            try {
                long v = new java.math.BigDecimal(n.replace(",", "")).movePointRight(2).longValueExact();
                if (v > 0 && v < 100000000000L) return v;
            } catch (ArithmeticException e) { /* not a usable amount, try the next one */ }
        }
        return 0;
    }

    static String first(Pattern p, String s) { Matcher m = p.matcher(s); return m.find() ? m.group(1) : ""; }

    static String payee(Pattern[] ps, String s) {
        for (Pattern p : ps) {
            Matcher m = p.matcher(s);
            while (m.find()) {
                String v = m.group(1).trim().replaceAll("^(?:VPA|UPI|M/s\\.?|Mr\\.?|Ms\\.?|Mrs\\.?)[\\s:]+", "").replaceAll("[\\s*:_-]+$", "").trim();
                if (v.length() < 2 || !Pattern.compile("[A-Za-z]").matcher(v).find()) continue;
                if (Pattern.compile("^(your|the|a/c|ac|acct|account|you|(rs|inr)\\b|₹|(kotak|hdfc|icici|idfc|yes)( first)? ?bank)", CI).matcher(v).find()) continue;
                return v.length() > 60 ? v.substring(0, 60) : v;
            }
        }
        return "";
    }

    /** The account a message is about, by its name in finance.json, or empty. */
    static String account(String s, String label, List<String> known) {
        // Read "from" / "on your" side first, so a payee's bank is not taken for yours.
        Matcher m = Pattern.compile("(?:from|using|on|in|your|via)\\s+(?:your\\s+)?((?:kotak|hdfc|icici|idfc|yes ?bank|scapia|federal)[^\\n.;]{0,60})", CI).matcher(s);
        String near = m.find() ? m.group(1) : "";
        String a = accountIn(near, s, known);
        if (a.isEmpty()) a = accountIn(label, s, known);
        if (a.isEmpty()) a = accountIn(s, s, known);
        return a;
    }
    /** What a message can call a bank, the word for it in account names, and the names used until finance.json has its own. */
    private static final String[][] BANKS = {
        {"scapia|federal|fedbnk", "scapia|federal", "Federal Bank", "Scapia card"}, {"kotak", "kotak", "Kotak", "Kotak card"}, {"hdfc", "hdfc", "HDFC Bank", "HDFC card"},
        {"icici", "icici", "ICICI Bank", "ICICI card"}, {"idfc", "idfc", "IDFC Bank", "IDFC card"}, {"yes ?bank|yesbnk", "yes ?bank", "Yes Bank", "Yes Bank card"},
    };
    private static String accountIn(String w, String all, List<String> known) {
        boolean card = p("credit card|\\bcard\\b").matcher(all).find() && !p("debit card").matcher(all).find();
        for (String[] b : BANKS) {
            if (!p(b[0]).matcher(w).find()) continue;
            if (known.isEmpty()) return card ? b[3] : b[2];
            // The account of the right kind, or else the only one there is with this bank.
            String first = "";
            for (String n : known) if (p(b[1]).matcher(n).find()) { if (p("card").matcher(n).find() == card) return n; if (first.isEmpty()) first = n; }
            return first;
        }
        return "";
    }

    private static final String[][] CATS = {
        {"Groceries", "instamart|blinkit|grofers|zepto|bigbasket|grocer|supermar|lulu|hypermar|fresh|\\bmart\\b|dmart|milk"},
        {"Fuel and car", "shell|fuel|petrol|indian ?oil|bpcl|hpcl|hindustan petro|car wash|parkplus|fastag|parking|honda"},
        {"Travel and entertainment", "agoda|flight|redbus|irctc|railway|airbnb|makemytrip|mmt|easemytrip|indigo|rapido|roppen|namma|uber|\\bola\\b|pvr|bookmyshow|cinepolis|playstation|playo|district|resort|metro"},
        {"Eating out and delivery", "swiggy|zomato|eternal|cafe|coffee|restau|pizza|kfc|bake|dining|dineout|food|brew|domino|\\btea\\b|chaayos|biriy|hotel|burger|mcdonald|starbucks|liquor|wine|\\bbar\\b|kabab|kebab"},
        {"Internet, rentals, subscriptions", "rentomojo|furlenco|\\bjio|airtel|google|youtube|netflix|prime video|spotify|cursor|claude|anthropic|openai|godaddy|vercel|hotstar"},
        {"Health", "hospit|pharma|medical|apollo|clinic|optical|1mg|netmeds|diagnost"},
        {"Insurance", "insur|hdfc ?ergo|acko|iciciprulife|policybazaar"},
        {"Rent", "cred\\.?rent|house rent"},
        {"Shopping", "amazon|myntra|nykaa|flipkart|ajio|meesho|cred ?store|asics|h ?& ?m\\b|xiaomi|fashion|croma|ikea|decathlon"},
    };
    /** Empty when nothing fits, which puts the payment on the review list. */
    public static String category(String s) {
        for (String[] c : CATS) if (p(c[1]).matcher(s).find()) return c[0];
        return "";
    }

    /** Hides all but the last 4 digits of long numbers, and links. Amounts keep their digits. */
    static String mask(String s) {
        s = s.replaceAll("https?://\\S+", "[link]");
        Matcher m = Pattern.compile("(?<![\\d.,])\\d{7,}(?![\\d]*[.,]\\d)").matcher(s);
        StringBuffer b = new StringBuffer();
        while (m.find()) { String d = m.group(); m.appendReplacement(b, "xx" + d.substring(d.length() - 4)); }
        m.appendTail(b);
        String t = b.toString();
        return t.length() > 400 ? t.substring(0, 400) : t;
    }
    private Parser() {}
}
