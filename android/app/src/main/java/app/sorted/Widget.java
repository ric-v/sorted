package app.sorted;

import android.app.PendingIntent;
import android.appwidget.*;
import android.content.*;
import android.view.View;
import android.widget.RemoteViews;
import org.json.*;

/** The home screen widget: what is safe to spend today, and a plus. Dart says what it shows, for a few days ahead. */
public class Widget extends AppWidgetProvider {
    private static int[] ids(Context c) { return AppWidgetManager.getInstance(c).getAppWidgetIds(new ComponentName(c, Widget.class)); }
    static boolean any(Context c) { return ids(c).length > 0; }
    static void say(Context c, String days) { Phone.prefs(c).edit().putString("widget", days).apply(); draw(c, ids(c)); }

    @Override public void onEnabled(Context c) { Engine.ask(c.getApplicationContext(), "widget", null, null); }
    /** Android calls this every half hour, which also brings in the next day. */
    @Override public void onUpdate(Context c, AppWidgetManager m, int[] ids) { draw(c, ids); }
    @Override public void onDisabled(Context c) { Phone.prefs(c).edit().remove("widget").apply(); }

    private static PendingIntent open(Context c, int code, String page) {
        Intent i = new Intent(c, MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        if (!page.isEmpty()) i.putExtra("page", page);
        return PendingIntent.getActivity(c, code, i, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    private static void draw(Context c, int[] ids) {
        String line = "Sorted", sum = ""; boolean good = true, old = false;
        try {
            JSONArray l = new JSONArray(Phone.prefs(c).getString("widget", "[]")); long now = System.currentTimeMillis();
            for (int k = 0; k < l.length(); k++) { JSONObject x = l.getJSONObject(k); if (x.getLong("from") > now) break; line = x.getString("line"); sum = x.getString("sum"); good = x.getBoolean("good"); old = now - x.getLong("from") > 86400000L; }
        } catch (JSONException e) { /* nothing to show yet */ }
        // What was worked out too long ago is not shown as if it were true.
        if (old) { line = "Sorted"; sum = ""; }
        for (int id : ids) {
            RemoteViews v = new RemoteViews(c.getPackageName(), R.layout.widget);
            v.setTextViewText(R.id.line, line);
            v.setTextViewText(R.id.sum, sum);
            v.setViewVisibility(R.id.sum, sum.isEmpty() ? View.GONE : View.VISIBLE);
            v.setTextColor(R.id.sum, c.getColor(good ? R.color.widget_text : R.color.widget_warn));
            v.setOnClickPendingIntent(R.id.box, open(c, 71, "today"));
            v.setOnClickPendingIntent(R.id.add, open(c, 72, "quick"));
            AppWidgetManager.getInstance(c).updateAppWidget(id, v);
        }
    }
}
