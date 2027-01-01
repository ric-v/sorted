package app.sorted;

import android.app.*;
import android.content.*;
import android.graphics.drawable.Icon;
import android.os.Build;
import android.service.quicksettings.*;
import java.util.function.Consumer;

/** The Quick Settings button. It opens the line to type a payment in. */
public class Tile extends TileService {
    @Override public void onStartListening() {
        android.service.quicksettings.Tile t = getQsTile(); if (t == null) return;
        t.setState(android.service.quicksettings.Tile.STATE_INACTIVE); t.updateTile();
    }
    @Override public void onClick() {
        if (isLocked()) unlockAndRun(new Runnable() { public void run() { open(); } }); else open();
    }
    private void open() {
        Intent i = new Intent(this, MainActivity.class).putExtra("page", "quick").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        if (Build.VERSION.SDK_INT >= 34) startActivityAndCollapse(PendingIntent.getActivity(this, 73, i, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE));
        else startActivityAndCollapse(i);
    }
    /** Android asks whether to add the button. From Android 13 on. */
    static void ask(Activity a) {
        if (Build.VERSION.SDK_INT < 33) return;
        ((StatusBarManager) a.getSystemService(Context.STATUS_BAR_SERVICE)).requestAddTileService(new ComponentName(a, Tile.class), a.getString(R.string.tile), Icon.createWithResource(a, R.drawable.note), a.getMainExecutor(), new Consumer<Integer>() { public void accept(Integer x) { } });
    }
}
