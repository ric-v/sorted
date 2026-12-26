package app.sorted;

import android.content.*;
import android.os.*;
import android.util.Log;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.embedding.engine.dart.DartExecutor;
import io.flutter.plugin.common.*;
import java.util.*;

/**
 * Runs the Dart side, which holds all data and rules. The screens and the background work share one engine, so that only one of them ever changes the data.
 * It starts when it is needed and stops a minute after the last work, unless the screens are open.
 */
final class Engine {
    interface Done { void done(Object answer); }

    private static final class Ask {
        final String what; final Object with; final Done done;
        Ask(String what, Object with, Done done) { this.what = what; this.with = with; this.done = done; }
    }

    private static final String TAG = "Sorted";
    private static final long IDLE = 60000, START = 90000;
    private static final Handler main = new Handler(Looper.getMainLooper());
    private static final List<Ask> waiting = new ArrayList<Ask>();
    private static FlutterEngine engine;
    private static MethodChannel channel;
    private static boolean ready;
    private static int busy;
    /** The open window, for what only a window can do. */
    static volatile MainActivity screen;

    /** The engine, started if it is not running. On the main thread only. */
    static FlutterEngine get(Context c) {
        if (engine != null) return engine;
        engine = new FlutterEngine(c.getApplicationContext());
        BinaryMessenger m = engine.getDartExecutor().getBinaryMessenger();
        Phone phone = new Phone(c.getApplicationContext());
        // Two queues away from the main thread: a slow cloud file must not hold up the rest.
        channel = listen(m, "sorted/phone", phone);
        listen(m, "sorted/files", phone);
        engine.getDartExecutor().executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault());
        main.removeCallbacks(late); main.postDelayed(late, START);
        return engine;
    }
    private static MethodChannel listen(BinaryMessenger m, String name, final Phone phone) {
        MethodChannel ch = new MethodChannel(m, name, StandardMethodCodec.INSTANCE, m.makeBackgroundTaskQueue());
        ch.setMethodCallHandler(new MethodChannel.MethodCallHandler() {
            @Override public void onMethodCall(MethodCall c, MethodChannel.Result r) {
                try { r.success(phone.call(c.method, c.arguments instanceof List ? (List<?>) c.arguments : Collections.emptyList())); }
                catch (NoSuchMethodException x) { r.notImplemented(); }
                catch (Phone.Refused x) { r.error(x.getMessage(), null, null); }
                catch (Exception x) { Log.w(TAG, c.method + " failed: " + x.getClass().getSimpleName()); r.error("failed", null, null); }
            }
        });
        return ch;
    }

    /** Dart listens now, so what came in meanwhile can go to it. */
    static void ready() { main.post(new Runnable() { public void run() {
        ready = true; main.removeCallbacks(late);
        List<Ask> l = new ArrayList<Ask>(waiting); waiting.clear();
        for (Ask a : l) send(a);
    }}); }

    /** Asks Dart to do something. The answer comes on the main thread, and is null when it failed. */
    static void ask(final Context c, final String what, final Object with, final Done done) { main.post(new Runnable() { public void run() {
        Ask a = new Ask(what, with, done); busy++; main.removeCallbacks(stop);
        try { get(c); } catch (RuntimeException e) { Log.e(TAG, "could not start: " + e.getClass().getSimpleName()); end(a, null); return; }
        if (ready) send(a); else waiting.add(a);
    }}); }

    private static void send(final Ask a) {
        channel.invokeMethod(a.what, a.with, new MethodChannel.Result() {
            @Override public void success(Object o) { end(a, o); }
            @Override public void error(String code, String message, Object details) { Log.w(TAG, a.what + " did not finish"); end(a, null); }
            @Override public void notImplemented() { end(a, null); }
        });
    }
    private static void end(Ask a, Object answer) {
        busy--;
        try { if (a.done != null) a.done.done(answer); } finally { rest(); }
    }

    /** Stops the engine soon if nothing needs it. */
    static void rest() { main.removeCallbacks(stop); if (busy == 0 && screen == null) main.postDelayed(stop, IDLE); }
    private static final Runnable stop = new Runnable() { public void run() { if (busy == 0 && screen == null) drop(); } };
    /** Dart did not start. The next work tries again. */
    private static final Runnable late = new Runnable() { public void run() {
        if (ready || screen != null) return;
        Log.e(TAG, "did not start in time");
        List<Ask> l = new ArrayList<Ask>(waiting); waiting.clear(); drop();
        for (Ask a : l) end(a, null);
    }};
    private static void drop() { FlutterEngine e = engine; engine = null; channel = null; ready = false; if (e != null) e.destroy(); }
    private Engine() {}
}
