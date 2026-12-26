package app.sorted;

import android.content.*;
import android.graphics.*;
import android.media.ExifInterface;
import android.net.Uri;
import android.util.Base64;
import java.io.*;

/** Receipt photos. They stay in the app's own folder on the phone and are not part of finance.json. */
final class Receipts {
    private static final int SIDE = 1600;
    private static File file(Context c, String id) { File d = new File(c.getFilesDir(), "receipts"); d.mkdirs(); return new File(d, id.replaceAll("[^A-Za-z0-9-]", "_") + ".jpg"); }

    /** Keeps a smaller copy, turned the right way up. */
    static void save(Context c, String id, Uri u) throws IOException {
        File raw = new File(c.getCacheDir(), "receipt.part"), part = new File(c.getCacheDir(), "receipt.jpg");
        try {
            InputStream i = c.getContentResolver().openInputStream(u); if (i == null) throw new IOException("closed");
            OutputStream o = new FileOutputStream(raw); byte[] b = new byte[16384]; int n; long all = 0;
            try { while ((n = i.read(b)) > 0) { o.write(b, 0, n); if ((all += n) > 60000000) throw new IOException("too large"); } } finally { i.close(); o.close(); }
            BitmapFactory.Options s = new BitmapFactory.Options(); s.inJustDecodeBounds = true; BitmapFactory.decodeFile(raw.getPath(), s);
            int big = Math.max(s.outWidth, s.outHeight); if (big <= 0) throw new IOException("not a picture");
            s = new BitmapFactory.Options(); s.inSampleSize = 1; while (big / (s.inSampleSize * 2) >= SIDE) s.inSampleSize *= 2;
            Bitmap m = BitmapFactory.decodeFile(raw.getPath(), s); if (m == null) throw new IOException("not a picture");
            int turn = 0; try { turn = new ExifInterface(raw.getPath()).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1); } catch (IOException e) { /* no orientation stored */ }
            float k = Math.min(1f, SIDE / (float) Math.max(m.getWidth(), m.getHeight())); Matrix x = new Matrix(); x.postScale(k, k); x.postRotate(turn == 6 ? 90 : turn == 3 ? 180 : turn == 8 ? 270 : 0);
            m = Bitmap.createBitmap(m, 0, 0, m.getWidth(), m.getHeight(), x, true);
            o = new FileOutputStream(part); try { m.compress(Bitmap.CompressFormat.JPEG, 80, o); } finally { o.close(); }
            if (!part.renameTo(file(c, id))) throw new IOException("not saved");
        } finally { raw.delete(); part.delete(); }
    }
    static String read(Context c, String id) {
        File f = file(c, id); if (!f.exists()) return "";
        try { byte[] b = new byte[(int) f.length()]; DataInputStream i = new DataInputStream(new FileInputStream(f)); try { i.readFully(b); } finally { i.close(); } return "data:image/jpeg;base64," + Base64.encodeToString(b, Base64.NO_WRAP); }
        catch (IOException e) { return ""; }
    }
    static void remove(Context c, String id) { file(c, id).delete(); }
    private Receipts() {}
}
