package com.ryhandd.ryoptimizer;

import android.annotation.TargetApi;
import android.app.StatusBarManager;
import android.content.ComponentName;
import android.content.Context;
import android.graphics.drawable.Icon;
import android.os.Handler;
import android.os.Looper;
import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;

import org.json.JSONObject;

/** Quick Settings tiles. Android only runs them while the panel is open, so they cost nothing otherwise. */
final class Tiles {
    private Tiles() {
    }

    private abstract static class Base extends TileService {
        final Handler ui = new Handler(Looper.getMainLooper());
        volatile boolean busy;

        /** Runs off the main thread: the module service answers over a socket. */
        abstract void refresh();

        void bg(Runnable r) {
            new Thread(r, "ry-tile").start();
        }

        void show(int state, String subtitle) {
            ui.post(() -> {
                Tile t = getQsTile();
                if (t == null) return;
                t.setState(state);
                t.setSubtitle(subtitle);
                t.updateTile();
            });
        }

        @Override
        public void onStartListening() {
            if (!busy) bg(this::refresh);
        }
    }

    /** Focus Mode on/off. */
    public static final class Focus extends Base {
        private boolean read() throws Exception {
            return "1".equals(new JSONObject(Ctl.call("conf")).optString("ENABLED"));
        }

        private void showState(boolean on) {
            show(on ? Tile.STATE_ACTIVE : Tile.STATE_INACTIVE, getString(on ? R.string.on : R.string.off));
        }

        @Override
        void refresh() {
            try {
                showState(read());
            } catch (Exception e) {
                show(Tile.STATE_UNAVAILABLE, getString(R.string.no_service));
            }
        }

        @Override
        public void onClick() {
            if (busy) return;
            busy = true;
            bg(() -> {
                try {
                    boolean on = !read();
                    boolean ok = new JSONObject(Ctl.call("set ENABLED " + (on ? 1 : 0))).optBoolean("ok");
                    showState(ok == on);
                } catch (Exception e) {
                    show(Tile.STATE_UNAVAILABLE, getString(R.string.no_service));
                } finally {
                    busy = false;
                }
            });
        }
    }

    /** One-tap RAM boost. */
    public static final class Boost extends Base {
        @Override
        void refresh() {
            try {
                Ctl.call("ping");
                show(Tile.STATE_INACTIVE, getString(R.string.tap_to_boost));
            } catch (Exception e) {
                show(Tile.STATE_UNAVAILABLE, getString(R.string.no_service));
            }
        }

        @Override
        public void onClick() {
            if (busy) return;
            busy = true;
            show(Tile.STATE_ACTIVE, getString(R.string.boosting));
            bg(() -> {
                try {
                    JSONObject r = new JSONObject(Ctl.call("ram"));
                    long kb = r.optBoolean("ok") ? r.getJSONObject("ram").optLong("freed") : 0;
                    show(Tile.STATE_INACTIVE, getString(R.string.freed, kb / 1024));
                } catch (Exception e) {
                    show(Tile.STATE_UNAVAILABLE, getString(R.string.no_service));
                } finally {
                    busy = false;
                }
            });
        }
    }

    /** Ask Android to add a tile (Android 13+). False when the user has to do it by hand. */
    static boolean add(Context c, String name) {
        if (android.os.Build.VERSION.SDK_INT < 33) return false;
        return V33.add(c, "focus".equals(name));
    }

    @TargetApi(33)
    private static final class V33 {
        static boolean add(Context c, boolean focus) {
            StatusBarManager m = c.getSystemService(StatusBarManager.class);
            if (m == null) return false;
            m.requestAddTileService(new ComponentName(c, focus ? Focus.class : Boost.class),
                    c.getString(focus ? R.string.tile_focus : R.string.tile_boost),
                    Icon.createWithResource(c, focus ? R.drawable.ic_tile_focus : R.drawable.ic_tile_boost),
                    c.getMainExecutor(), r -> { });
            return true;
        }
    }
}
