package app.sorted;

import android.app.job.*;
import android.content.*;
import android.net.Uri;
import android.util.AtomicFile;
import android.util.Log;
import java.io.*;
import java.nio.charset.Charset;
import java.util.*;
import java.util.concurrent.*;
import org.json.*;

/** Keeps the ledger on the phone and in step with the shared finance.json that you picked. */
final class App {
    static final Charset U = Charset.forName("UTF-8");
    private static Ledger ledger;
    private static final ExecutorService io = Executors.newSingleThreadExecutor();
    static volatile Runnable onChange;

    static synchronized Ledger ledger(Context c) {
        if (ledger == null) {
            AtomicFile f = file(c);
            try {
                ledger = new Ledger(f.getBaseFile().exists() ? new String(f.readFully(), U) : null);
                // Older ledgers have no account names.
                if (!ledger.d.has("accounts") && hist(c) != null) ledger.names(hist(c));
            }
            catch (Exception e) {
                // Never overwrite a file that cannot be read: set it aside.
                f.getBaseFile().renameTo(new File(c.getFilesDir(), "ledger-unreadable-" + System.currentTimeMillis() + ".json"));
                try { ledger = new Ledger(null); } catch (JSONException x) { throw new IllegalStateException(x); }
            }
        }
        return ledger;
    }
    private static AtomicFile file(Context c) { return new AtomicFile(new File(c.getFilesDir(), "ledger.json")); }

    private static String history;
    private static JSONObject parsed;
    /** Goes up with every change, so that what is worked out from the data is kept until the next one. */
    static int version;
    private static int dupAt = -1; private static JSONObject dup;
    private static Portable.Index index;
    /** Goes up with everything saved, also what needs no new look at the data. */
    private static int saves;

    /** Reads the statement rows without making the pages wait. Only the last step holds the data. */
    static void prepare(Context c) {
        String h; synchronized (App.class) { h = history(c); if (h.isEmpty() || parsed != null && index != null) return; }
        try {
            JSONObject p = new JSONObject(h); Portable.Index x = new Portable.Index(p);
            synchronized (App.class) { if (h.equals(history)) { if (parsed == null) parsed = p; if (index == null) index = x; } }
        } catch (JSONException e) { Log.w("Sorted", "history not read"); }
    }
    /** What the pages showed last, so that they can open before everything is worked out again. */
    static String last(Context c) { return read(c, "last.json"); }
    static void last(Context c, String s) { try { write(c, "last.json", s); } catch (IOException e) { /* the next opening is slower, nothing more */ } }
    static synchronized String history(Context c) {
        if (history == null) { String s = read(c, "history.json"); history = s == null ? "" : s; }
        return history;
    }
    /** The same, ready to read. It must not be changed. Null when nothing is loaded. */
    static synchronized JSONObject hist(Context c) {
        if (parsed == null && !history(c).isEmpty()) try { parsed = new JSONObject(history(c)); } catch (JSONException e) { Log.w("Sorted", "history not read"); }
        return parsed;
    }
    /** Captured payments that are already on a statement. */
    static synchronized JSONObject matches(Context c) throws JSONException {
        if (history(c).isEmpty()) return new JSONObject();
        if (index == null) index = new Portable.Index(hist(c));
        if (dup == null || dupAt != version) { dup = index.match(ledger(c).d.getJSONArray("entries"), TimeZone.getDefault()); dupAt = version; }
        return dup;
    }

    private static String read(Context c, String name) {
        AtomicFile f = new AtomicFile(new File(c.getFilesDir(), name));
        try { return f.getBaseFile().exists() ? new String(f.readFully(), U) : null; } catch (IOException e) { return null; }
    }
    private static void write(Context c, String name, String s) throws IOException {
        AtomicFile f = new AtomicFile(new File(c.getFilesDir(), name)); FileOutputStream o = null;
        try { o = f.startWrite(); o.write(s.getBytes(U)); f.finishWrite(o); } catch (IOException e) { if (o != null) f.failWrite(o); throw e; }
    }
    private static byte[] all(InputStream in) throws IOException {
        ByteArrayOutputStream b = new ByteArrayOutputStream(); byte[] buf = new byte[16384]; int k;
        try { while ((k = in.read(buf)) > 0) { b.write(buf, 0, k); if (b.size() > 20000000) throw new IOException("too large"); } } finally { in.close(); }
        return b.toByteArray();
    }

    /** Merges a finance.json with what the phone holds and keeps the result on the phone. Returns the text to write back, or null when nothing changed. Throws before changing anything when the file is wrong. */
    private static String merge(Context c, String latest, String loaded) throws IOException, JSONException {
        // The merge takes a moment, so the pages do not wait for it. When something was saved meanwhile it is done again.
        for (int i = 0; i < 2; i++) {
            Ledger l; int at; synchronized (App.class) { l = new Ledger(ledger(c).d.toString()); at = saves; }
            long now = System.currentTimeMillis(); String[] r = merged(l, latest, loaded, now);
            synchronized (App.class) { if (at == saves) { keep(c, l, r, now); return r[0]; } }
        }
        synchronized (App.class) { Ledger l = new Ledger(ledger(c).d.toString()); long now = System.currentTimeMillis(); String[] r = merged(l, latest, loaded, now); keep(c, l, r, now); return r[0]; }
    }
    /** What to write back or null, the whole file, and its statement rows. */
    private static String[] merged(Ledger l, String latest, String loaded, long now) throws JSONException {
        String out = Portable.merge(latest, loaded, l, now, TimeZone.getDefault()), full = out == null ? latest : out, h = Portable.history(new JSONObject(full)).toString();
        return new String[]{out, full, h};
    }
    private static void keep(Context c, Ledger l, String[] r, long now) throws IOException, JSONException {
        String full = r[1], h = r[2];
        if (!h.equals(history(c))) { l.history(new JSONObject(h), now); write(c, "history.json", h); history = h; index = null; parsed = null; }
        write(c, "finance.json", full);
        write(c, "ledger.json", l.d.toString()); ledger = l; version++; saves++;
    }

    /** Takes in a finance.json made elsewhere. It is kept until its changes have reached the shared file. */
    private static synchronized void load(Context c, InputStream in) throws IOException, JSONException {
        String s = new String(all(in), U), have = read(c, "finance.json"), earlier = read(c, "loaded.json");
        merge(c, have == null ? s : have, have == null ? null : s);
        if (earlier != null) { String both = Portable.merge(earlier, s, new Ledger(null), System.currentTimeMillis(), TimeZone.getDefault()); if (both != null) s = both; }
        write(c, "loaded.json", s);
        change(c, true, new Change() { public boolean run(Ledger l) { l.d.remove("histError"); return true; } });
    }

    /** Takes in a file that was copied over USB into the app's own folder. */
    static void pickUp(final Context ctx) {
        final Context c = ctx.getApplicationContext();
        io.execute(new Runnable() { public void run() {
            File dir = c.getExternalFilesDir(null), f = dir == null ? null : new File(dir, "finance.json");
            // The pages of a newer app version can need more from the data file than an older version took out of it.
            String have = read(c, "finance.json");
            if (have != null && !history(c).startsWith("{\"v\":2,")) try { merge(c, have, null); changed(); } catch (Exception e) { Log.w("Sorted", "data file not read again"); }
            if (f == null || !f.exists()) return;
            try { load(c, new FileInputStream(f)); f.delete(); }
            catch (Exception e) { Log.w("Sorted", "data file not taken in"); }
        }});
    }

    static void loadFrom(final Context ctx, final Uri u) {
        final Context c = ctx.getApplicationContext();
        io.execute(new Runnable() { public void run() {
            try { InputStream i = c.getContentResolver().openInputStream(u); if (i == null) throw new IOException(); load(c, i); }
            catch (Exception e) { change(c, false, new Change() { public boolean run(Ledger l) throws JSONException { l.d.put("histError", "That file is not a finance.json the app can read. Nothing was changed."); return true; } }); }
        }});
    }

    private static void put(Context c, Uri u, byte[] data) throws IOException {
        OutputStream o = c.getContentResolver().openOutputStream(u, "wt"); if (o == null) throw new IOException("closed");
        try { o.write(data); } finally { o.close(); }
        if (!Arrays.equals(get(c, u), data)) throw new IOException("differs");
    }
    private static byte[] get(Context c, Uri u) throws IOException {
        InputStream i = c.getContentResolver().openInputStream(u); if (i == null) throw new IOException("closed");
        return all(i);
    }

    /** Earlier versions of the shared file, newest first. Each is the version that a save from this phone replaced. */
    static File[] copies(Context c) {
        File[] f = new File(c.getFilesDir(), "copies").listFiles(); if (f == null) return new File[0];
        Arrays.sort(f, new Comparator<File>() { public int compare(File a, File b) { return b.getName().compareTo(a.getName()); } });
        return f;
    }
    /** Keeps the last 10 versions, and one a day for 30 days. */
    private static void keep(Context c, String s) throws IOException {
        File dir = new File(c.getFilesDir(), "copies"); dir.mkdirs();
        File part = new File(c.getFilesDir(), "copy.part");
        OutputStream o = new java.util.zip.GZIPOutputStream(new FileOutputStream(part));
        try { o.write(s.getBytes(U)); } finally { o.close(); }
        if (!part.renameTo(new File(dir, System.currentTimeMillis() + ".gz"))) throw new IOException("copy");
        Set<Long> days = new HashSet<Long>(); int n = 0;
        for (File f : copies(c)) {
            long day = Long.parseLong(f.getName().replace(".gz", "")) / 86400000L; boolean first = days.add(day);
            if (n++ >= 10 && !(first && days.size() <= 30)) f.delete();
        }
    }

    /** Writes a separate file: all data as it is now, or an earlier version when a name is given. */
    static void export(final Context ctx, final Uri u, final String where, final String copy) {
        final Context c = ctx.getApplicationContext();
        io.execute(new Runnable() { public void run() {
            String err = "";
            try {
                String s;
                if (copy != null) s = new String(all(new java.util.zip.GZIPInputStream(new FileInputStream(new File(new File(c.getFilesDir(), "copies"), new File(copy).getName())))), U);
                else { s = read(c, "finance.json"); if (s == null) throw new IOException("nothing loaded"); String m = merge(c, s, null); if (m != null) s = m; }
                put(c, u, s.getBytes(U));
            } catch (Exception e) { err = "Could not save the copy. Try again, or choose another place."; }
            final String er = err;
            change(c, false, new Change() { public boolean run(Ledger l) throws JSONException { l.d.put("dataError", er); if (er.isEmpty()) l.d.put("dataSaved", System.currentTimeMillis()).put("dataWhere", where); return true; } });
        }});
    }

    private static void changed() { Runnable r = onChange; if (r != null) r.run(); }

    interface Change { boolean run(Ledger l) throws JSONException; }

    /** Runs a change, saves it on the phone, then queues the copy. */
    static boolean change(Context c, boolean sync, Change ch) { return change(c, sync, ch, true); }
    /** Saves something that the pages do not show. */
    static void quiet(Context c, Change ch) { change(c, false, ch, false); }
    private static boolean change(Context c, boolean sync, Change ch, boolean shown) {
        synchronized (App.class) {
            Ledger l = ledger(c);
            try {
                saves++; if (shown) version++;
                if (!ch.run(l)) return false;
                if (sync) l.d.put("pending", true);
                AtomicFile f = file(c);
                FileOutputStream o = null;
                try { o = f.startWrite(); o.write(l.d.toString().getBytes(U)); f.finishWrite(o); }
                catch (IOException e) { if (o != null) f.failWrite(o); Log.e("Sorted", "save failed"); return false; }
            } catch (JSONException e) { return false; }
        }
        if (sync) schedule(c);
        if (shown) changed();
        return true;
    }

    /** A job survives the app being closed, waits for a connection, and Android retries it if the save fails. */
    static void schedule(Context c) {
        if (ledger(c).d.optString("cloud").isEmpty()) return;
        JobScheduler js = (JobScheduler) c.getSystemService(Context.JOB_SCHEDULER_SERVICE); ComponentName n = new ComponentName(c, SyncJob.class);
        js.schedule(new JobInfo.Builder(1, n).setMinimumLatency(3000).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setBackoffCriteria(60000, JobInfo.BACKOFF_POLICY_EXPONENTIAL).setPersisted(true).build());
        for (JobInfo j : js.getAllPendingJobs()) if (j.getId() == 2) return;
        // Brings in changes made by others while no payment comes in.
        js.schedule(new JobInfo.Builder(2, n).setPeriodic(3 * 3600000L).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY).setPersisted(true).build());
    }

    interface Done { void done(boolean ok); }

    /** Reads the shared file, merges, writes it back and checks it. A file that cannot be understood is never written to. */
    static void sync(final Context ctx, final Done done) {
        final Context c = ctx.getApplicationContext();
        io.execute(new Runnable() { public void run() {
            String uri, sending, loaded; boolean made;
            synchronized (App.class) {
                JSONObject d = ledger(c).d; uri = d.optString("cloud"); made = d.optBoolean("made"); loaded = read(c, "loaded.json");
                sending = made || d.optBoolean("sending") ? read(c, "finance.json") : null;
            }
            if (uri.isEmpty()) { done.done(true); return; }
            String err = ""; boolean retry = true;
            android.net.NetworkInfo net = ((android.net.ConnectivityManager) c.getSystemService(Context.CONNECTIVITY_SERVICE)).getActiveNetworkInfo();
            // Offline, a cloud app may show an old version, and saving on top of that would undo newer changes.
            if (net == null || !net.isConnected()) err = "No connection. Your changes are safe on the phone and will be saved when you are online.";
            else try {
                // A file this app has just made is still empty, and an unfinished save left only the start of what was sent.
                Uri u = Uri.parse(uri); byte[] raw = made ? new byte[0] : get(c, u); String latest = new String(raw, U);
                boolean cut = sending != null && begins(sending.getBytes(U), raw);
                String out;
                try { out = merge(c, cut ? sending : latest, loaded); }
                catch (JSONException e) { throw new IllegalArgumentException(e); }
                if (cut && out == null) out = sending;
                if (out != null) {
                    if (!cut) keep(c, latest);
                    sending(c, true); put(c, u, out.getBytes(U));
                }
                if (out != null || sending != null) sending(c, false);
                synchronized (App.class) { if (loaded != null && loaded.equals(read(c, "loaded.json"))) new AtomicFile(new File(c.getFilesDir(), "loaded.json")).delete(); }
            } catch (SecurityException e) { err = "The app lost access to the file. Choose it again."; retry = false; }
            catch (IllegalArgumentException e) { err = "That is not a finance.json the app can read, so nothing was changed in it. Choose the right file, or check it with the schema inside it."; retry = false; }
            catch (Exception e) { err = "Could not save to the file. Your changes are safe on the phone, and the app will try again."; }
            final String er = err;
            change(c, false, new Change() { public boolean run(Ledger l) throws JSONException {
                l.d.put("syncError", er);
                if (er.isEmpty()) l.d.put("synced", System.currentTimeMillis()).put("pending", false);
                return true;
            }});
            // A payment captured during the save goes out with the next one.
            if (er.isEmpty()) try {
                String f; Ledger l; synchronized (App.class) { f = read(c, "finance.json"); l = new Ledger(ledger(c).d.toString()); }
                if (Portable.merge(f, null, l, System.currentTimeMillis(), TimeZone.getDefault()) != null) change(c, true, new Change() { public boolean run(Ledger x) { return true; } });
            } catch (JSONException e) { /* the next save reports it */ }
            done.done(er.isEmpty() || !retry);
        }});
    }
    /** True when part is an unfinished copy of whole. Compared as bytes, because a cut can fall inside a character. */
    private static boolean begins(byte[] whole, byte[] part) { return part.length < whole.length && Arrays.equals(Arrays.copyOf(whole, part.length), part); }
    private static void sending(Context c, final boolean on) { change(c, false, new Change() { public boolean run(Ledger l) throws JSONException { l.d.put("sending", on); if (!on) l.d.remove("made"); return true; } }); }
    private App() {}
}
