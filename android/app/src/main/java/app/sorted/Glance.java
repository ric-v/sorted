package app.sorted;

import android.content.Context;
import android.os.Build;
import android.view.View;
import android.widget.RemoteViews;
import org.json.*;

/** What Dart worked out for outside the app, for a few days ahead. See glance() in lib/device/widget.dart. */
final class Glance {
    private static final int SLACK = 86400000;
    final JSONObject all;
    private Glance(JSONObject all) { this.all = all; }

    static void keep(Context c, String s) { Phone.prefs(c).edit().putString("widget", s).apply(); }
    static Glance of(Context c) {
        try { return new Glance(new JSONObject(Phone.prefs(c).getString("widget", "{}"))); } catch (JSONException e) { return new Glance(new JSONObject()); }
    }
    String word(String k) { JSONObject w = all.optJSONObject("words"); return w == null ? "" : w.optString(k); }
    /** The entry of today, or null when there is none. What was worked out too long ago is not shown as if it were true. */
    static JSONObject today(JSONArray l) {
        long now = System.currentTimeMillis(); JSONObject x = null;
        for (int k = 0; l != null && k < l.length(); k++) { JSONObject d = l.optJSONObject(k); if (d == null || d.optLong("from") > now) break; x = d; }
        return x == null || now - x.optLong("from") > SLACK + 3600000L ? null : x;
    }

    static void text(RemoteViews v, int id, String s) { v.setTextViewText(id, s); v.setViewVisibility(id, s.isEmpty() ? View.GONE : View.VISIBLE); }
    static void color(Context c, RemoteViews v, int id, int color) { if (Build.VERSION.SDK_INT >= 31) v.setColor(id, "setTextColor", color); else v.setTextColor(id, c.getColor(color)); }
    static void share(RemoteViews v, int id, int share) { v.setViewVisibility(id, share < 0 ? View.GONE : View.VISIBLE); v.setProgressBar(id, 100, Math.max(0, share), false); }
}
