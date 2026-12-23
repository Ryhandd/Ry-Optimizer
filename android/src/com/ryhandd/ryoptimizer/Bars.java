package com.ryhandd.ryoptimizer;

import android.annotation.TargetApi;
import android.graphics.Insets;
import android.view.View;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;

/**
 * Edge-to-edge window and system bar icon colors.
 * The insets API used on Android 11+ does not exist on Android 10, so it lives in its own
 * class (V30) that is only touched on versions that have it.
 */
final class Bars {
    private static final boolean MODERN = android.os.Build.VERSION.SDK_INT >= 30;

    private Bars() {
    }

    /** Draw behind the bars, but keep the content clear of bars, notch and keyboard. */
    static void edgeToEdge(Window w, View root) {
        if (MODERN) V30.edgeToEdge(w, root);
        else V29.edgeToEdge(root);
    }

    static void setLight(Window w, boolean light) {
        if (MODERN) V30.setLight(w, light);
        else V29.setLight(w, light);
    }

    @TargetApi(30)
    private static final class V30 {
        static void edgeToEdge(Window w, View root) {
            w.setDecorFitsSystemWindows(false);
            root.setOnApplyWindowInsetsListener((v, insets) -> {
                Insets i = insets.getInsets(WindowInsets.Type.systemBars()
                        | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
                v.setPadding(i.left, i.top, i.right, i.bottom);
                return WindowInsets.CONSUMED;
            });
        }

        static void setLight(Window w, boolean light) {
            WindowInsetsController c = w.getInsetsController();
            if (c == null) return;
            int mask = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                    | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
            c.setSystemBarsAppearance(light ? mask : 0, mask);
        }
    }

    @SuppressWarnings("deprecation")
    private static final class V29 {
        private static final int EDGE = View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION;

        static void edgeToEdge(View root) {
            root.setOnApplyWindowInsetsListener((v, insets) -> {
                // Includes the keyboard, because the activity uses adjustResize
                v.setPadding(insets.getSystemWindowInsetLeft(), insets.getSystemWindowInsetTop(),
                        insets.getSystemWindowInsetRight(), insets.getSystemWindowInsetBottom());
                return insets.consumeSystemWindowInsets();
            });
        }

        static void setLight(Window w, boolean light) {
            w.getDecorView().setSystemUiVisibility(EDGE | (light
                    ? View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR : 0));
        }
    }
}
