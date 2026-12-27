package app.sorted;

import android.graphics.*;
import com.google.android.gms.tasks.Tasks;
import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.text.*;
import com.google.mlkit.vision.text.latin.TextRecognizerOptions;
import java.nio.ByteBuffer;
import java.util.concurrent.TimeUnit;

/** Reads scanned statements with ML Kit. Its model is part of the app, and its reports to Google are taken out in the manifest. */
final class Letters {
    private Letters() {}

    /** Five numbers for each letter: its code, left, right, top and bottom. A line's letters share its top and bottom, so that a comma stays on the line. */
    static int[] read(byte[] data, int w, int h) throws Exception {
        Bitmap b;
        if (w > 0) { b = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888); b.copyPixelsFromBuffer(ByteBuffer.wrap(data)); }
        else {
            BitmapFactory.Options o = new BitmapFactory.Options(); o.inJustDecodeBounds = true;
            BitmapFactory.decodeByteArray(data, 0, data.length, o);
            int s = 1; while (Math.max(o.outWidth, o.outHeight) / s > 4200) s *= 2;
            o.inJustDecodeBounds = false; o.inSampleSize = s;
            b = BitmapFactory.decodeByteArray(data, 0, data.length, o);
        }
        if (b == null) return new int[0];
        TextRecognizer r = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS);
        try {
            Text t = Tasks.await(r.process(InputImage.fromBitmap(b, 0)), 4, TimeUnit.MINUTES); // slow phones need more than one
            int[] out = new int[5000]; int n = 0;
            for (Text.TextBlock k : t.getTextBlocks()) for (Text.Line l : k.getLines()) {
                Rect in = l.getBoundingBox(); if (in == null) continue;
                for (Text.Element e : l.getElements()) {
                    java.util.List<Text.Symbol> all = e.getSymbols();
                    for (int i = 0; i < all.size(); i++) {
                        Rect x = all.get(i).getBoundingBox(), next = i + 1 < all.size() ? all.get(i + 1).getBoundingBox() : null; String c = all.get(i).getText();
                        if (x == null || c.isEmpty()) continue;
                        if (n + 5 > out.length) out = java.util.Arrays.copyOf(out, out.length * 2);
                        // Letters of one word touch, so that a thin 1 leaves no gap.
                        out[n++] = c.codePointAt(0); out[n++] = x.left; out[n++] = next == null ? x.right : Math.max(x.left + 1, next.left);
                        out[n++] = in.top; out[n++] = in.bottom;
                    }
                }
            }
            return java.util.Arrays.copyOf(out, n);
        } finally { r.close(); b.recycle(); }
    }
}
