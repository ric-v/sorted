package app.sorted;

import android.app.PendingIntent;
import android.appwidget.*;
import android.content.*;
import android.os.Bundle;
import android.view.View;
import android.widget.RemoteViews;
import java.util.*;
import org.json.*;

/** The home screen widgets. This one is "Safe to spend", and the others extend it. Dart says what they show. */
public class Widget extends AppWidgetProvider {
    /** The names that Dart knows them by. */
    private static final Map<String, Class<? extends Widget>> ALL = new LinkedHashMap<String, Class<? extends Widget>>();
    static { ALL.put("today", WidgetToday.class); ALL.put("safe", Widget.class); ALL.put("next", WidgetNext.class); ALL.put("month", WidgetMonth.class); ALL.put("quick", WidgetQuick.class); }

    private static int[] ids(Context c, Class<?> k) { return AppWidgetManager.getInstance(c).getAppWidgetIds(new ComponentName(c, k)); }
    static List<String> present(Context c) { List<String> l = new ArrayList<String>(); for (Map.Entry<String, Class<? extends Widget>> e : ALL.entrySet()) if (ids(c, e.getValue()).length > 0) l.add(e.getKey()); return l; }
    static ComponentName named(Context c, String kind) { return new ComponentName(c, ALL.containsKey(kind) ? ALL.get(kind) : Widget.class); }
    static void drawAll(Context c) { for (Map.Entry<String, Class<? extends Widget>> e : ALL.entrySet()) for (int id : ids(c, e.getValue())) draw(c, e.getKey(), id); }
    private String kind() { for (Map.Entry<String, Class<? extends Widget>> e : ALL.entrySet()) if (e.getValue() == getClass()) return e.getKey(); return "safe"; }

    @Override public void onEnabled(Context c) { Engine.ask(c.getApplicationContext(), "widget", null, null); }
    @Override public void onDisabled(Context c) { if (Engine.screen != null) Engine.ask(c.getApplicationContext(), "rights", null, null); }
    /** Android calls this every half hour, which also brings in the next day. */
    @Override public void onUpdate(Context c, AppWidgetManager m, int[] ids) { for (int id : ids) draw(c, kind(), id); }
    @Override public void onAppWidgetOptionsChanged(Context c, AppWidgetManager m, int id, Bundle size) { draw(c, kind(), id); }

    static PendingIntent open(Context c, String page) {
        return PendingIntent.getActivity(c, ("widget " + page).hashCode(), new Intent(c, MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK).putExtra("page", page), PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    private static void draw(Context c, String kind, int id) {
        AppWidgetManager m = AppWidgetManager.getInstance(c); Bundle size = m.getAppWidgetOptions(id); Glance g = Glance.of(c);
        // Zero when the home screen does not say. Upright, a widget has its smallest width and its largest height.
        int wide = size.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH), high = size.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT);
        JSONObject x = Glance.today(g.all.optJSONArray("days")); if (x == null) x = new JSONObject();
        m.updateAppWidget(id, kind.equals("quick") ? quick(c, g) : kind.equals("month") ? month(c, g, x, wide) : kind.equals("next") ? next(c, g, x, high) : safe(c, g, x, kind.equals("today"), wide, high));
    }
    private static RemoteViews view(Context c, int layout, String page) { RemoteViews v = new RemoteViews(c.getPackageName(), layout); v.setOnClickPendingIntent(R.id.box, open(c, page)); return v; }

    private static RemoteViews safe(Context c, Glance g, JSONObject x, boolean today, int wide, int high) {
        RemoteViews v = view(c, today ? R.layout.widget_today : wide > 0 && wide < 170 && high >= 110 ? R.layout.widget_square : R.layout.widget, "today");
        Glance.text(v, R.id.line, x.optString("line", "Sorted")); Glance.text(v, R.id.sum, x.optString("sum"));
        Glance.color(c, v, R.id.sum, x.optBoolean("good", true) ? R.color.widget_text : R.color.widget_warn);
        v.setOnClickPendingIntent(R.id.add, open(c, "quick"));
        if (!today) return v;
        Glance.share(v, R.id.share, x.optInt("share", -1));
        v.removeAllViews(R.id.list);
        List<RemoteViews> rows = new ArrayList<RemoteViews>();
        if (!x.optString("spent").isEmpty()) rows.add(row(c, 0, g.word("spent"), "", x.optString("spent"), "today"));
        JSONArray due = x.optJSONArray("due");
        if (due != null && due.length() > 0) rows.add(due(c, due.optJSONArray(0), false));
        if (g.all.optInt("sort") > 0) rows.add(row(c, 0, g.word("toSort"), "", g.all.optString("sortText"), "review"));
        add(v, rows, high == 0 ? 3 : (high - 100) / 30);
        return v;
    }
    private static RemoteViews next(Context c, Glance g, JSONObject x, int high) {
        RemoteViews v = view(c, R.layout.widget_next, "renewals"); JSONArray due = x.optJSONArray("due"); int n = due == null ? 0 : due.length();
        Glance.text(v, R.id.line, n > 0 ? g.word("coming") : g.word("nothing").isEmpty() ? "Sorted" : g.word("nothing")); Glance.text(v, R.id.sum, x.optString("dueSum"));
        v.removeAllViews(R.id.list);
        List<RemoteViews> rows = new ArrayList<RemoteViews>();
        for (int k = 0; k < n; k++) rows.add(due(c, due.optJSONArray(k), true));
        add(v, rows, high == 0 ? 3 : Math.max(1, (high - 54) / 30));
        return v;
    }
    private static RemoteViews month(Context c, Glance g, JSONObject x, int wide) {
        RemoteViews v = view(c, R.layout.widget_month, "plan"); int share = x.optInt("share", -1); String left = x.optString("left");
        Glance.text(v, R.id.sum, left.isEmpty() ? "Sorted" : left); Glance.text(v, R.id.line, x.optString("for"));
        Glance.share(v, R.id.share, share); v.setTextViewText(R.id.percent, share + "%");
        v.setViewVisibility(R.id.round, share < 0 || (wide > 0 && wide < 150) ? View.GONE : View.VISIBLE);
        return v;
    }
    private static RemoteViews quick(Context c, Glance g) {
        RemoteViews v = new RemoteViews(c.getPackageName(), R.layout.widget_quick);
        int[] keys = {R.id.add, R.id.pay, R.id.photo, R.id.find}, names = {R.id.add_name, R.id.pay_name, R.id.photo_name, R.id.find_name}; String[] words = {"add", "pay", "photo", "find"};
        for (int k = 0; k < keys.length; k++) { v.setTextViewText(names[k], g.word(words[k])); v.setContentDescription(keys[k], g.word(words[k])); v.setOnClickPendingIntent(keys[k], open(c, k == 0 ? "quick" : words[k])); }
        return v;
    }

    private static void add(RemoteViews v, List<RemoteViews> rows, int room) {
        v.setViewVisibility(R.id.list, rows.isEmpty() || room < 1 ? View.GONE : View.VISIBLE);
        for (int k = 0; k < rows.size() && k < room; k++) v.addView(R.id.list, rows.get(k));
    }
    /** @param d name, day, amount and kind */
    private static RemoteViews due(Context c, JSONArray d, boolean icon) {
        String kind = d.optString(3);
        return row(c, !icon ? 0 : kind.equals("ends") ? R.drawable.due_ends : kind.equals("card") ? R.drawable.due_card : R.drawable.due_bill, d.optString(0), d.optString(1), d.optString(2), kind.equals("ends") ? "renewals" : "plan");
    }
    private static RemoteViews row(Context c, int icon, String name, String when, String amount, String page) {
        RemoteViews r = new RemoteViews(c.getPackageName(), R.layout.widget_row);
        if (icon == 0) r.setViewVisibility(R.id.icon, View.GONE); else r.setImageViewResource(R.id.icon, icon);
        r.setTextViewText(R.id.name, name); Glance.text(r, R.id.when, when); Glance.text(r, R.id.amount, amount);
        return r;
    }
}
