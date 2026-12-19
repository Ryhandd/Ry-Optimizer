package com.ryhandd.ryoptimizer;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.pm.ApplicationInfo;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.drawable.Drawable;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.LruCache;
import android.view.View;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.webkit.JavascriptInterface;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.regex.Pattern;

/**
 * Ry Optimizer: a single Activity with a WebView showing the module UI (bundled in assets/webroot).
 * The app needs no root grant of its own: every command goes to a tiny module service on 127.0.0.1,
 * which only serves this app and only runs ctl.sh commands.
 */
public class MainActivity extends Activity {

    private static final String HOST = "ry.app";
    private static final int PORT = 47321;
    private static final Pattern ARGS = Pattern.compile("[A-Za-z0-9_. -]{1,400}");
    private static final Pattern CALLBACK = Pattern.compile("[A-Za-z0-9_]{1,80}");
    private static final Map<String, String> MIME = new HashMap<>();

    static {
        MIME.put("html", "text/html");
        MIME.put("css", "text/css");
        MIME.put("js", "application/javascript");
        MIME.put("svg", "image/svg+xml");
        MIME.put("png", "image/png");
        MIME.put("json", "application/json");
    }

    private final Handler ui = new Handler(Looper.getMainLooper());
    private final ExecutorService pool = Executors.newCachedThreadPool();
    private final LruCache<String, byte[]> icons = new LruCache<String, byte[]>(2 * 1024 * 1024) {
        @Override protected int sizeOf(String k, byte[] v) { return v.length; }
    };
    private FrameLayout root;
    private WebView web;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        Window w = getWindow();
        w.setDecorFitsSystemWindows(false);

        root = new FrameLayout(this);
        // Keep content clear of the status bar, navigation bar, notch and keyboard
        root.setOnApplyWindowInsetsListener((v, insets) -> {
            android.graphics.Insets i = insets.getInsets(WindowInsets.Type.systemBars()
                    | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
            v.setPadding(i.left, i.top, i.right, i.bottom);
            return WindowInsets.CONSUMED;
        });

        if ((getApplicationInfo().flags & ApplicationInfo.FLAG_DEBUGGABLE) != 0) {
            WebView.setWebContentsDebuggingEnabled(true); // debug builds only
        }
        web = new WebView(this);
        web.setBackgroundColor(0);
        web.setOverScrollMode(View.OVER_SCROLL_NEVER);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        s.setSupportZoom(false);
        s.setTextZoom(100);
        s.setCacheMode(WebSettings.LOAD_NO_CACHE);
        web.setWebViewClient(new Client());
        web.addJavascriptInterface(new Bridge(), "ryApp");
        root.addView(web, new FrameLayout.LayoutParams(-1, -1));
        setContentView(root);
        applyBars(!isNight());
        web.loadUrl("https://" + HOST + "/index.html");
    }

    private boolean isNight() {
        return (getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK)
                == Configuration.UI_MODE_NIGHT_YES;
    }

    /** Background and system bar icon colors follow the UI theme (light/dark). */
    private void applyBars(boolean light) {
        root.setBackgroundColor(light ? 0xFFEEF2F6 : 0xFF07090C);
        WindowInsetsController c = getWindow().getInsetsController();
        if (c != null) {
            int mask = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
                    | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
            c.setSystemBarsAppearance(light ? mask : 0, mask);
        }
    }

    @Override
    public void onBackPressed() {
        // Let the UI close its sheet first; exit only when there is nothing to close
        web.evaluateJavascript("window.ryBack ? window.ryBack() : false", v -> {
            if (!"true".equals(v)) finish();
        });
    }

    @Override
    protected void onPause() {
        super.onPause();
        if (web != null) web.onPause(); // no rendering or polling while in the background
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (web != null) web.onResume();
    }

    @Override
    protected void onDestroy() {
        pool.shutdownNow();
        if (web != null) {
            web.removeJavascriptInterface("ryApp");
            web.destroy();
            web = null;
        }
        super.onDestroy();
    }

    // ------------------------------------------------------------------ WebView

    private class Client extends WebViewClient {
        @Override
        public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest req) {
            Uri u = req.getUrl();
            if (!HOST.equals(u.getHost())) return null;
            String path = u.getPath() == null ? "/" : u.getPath();
            try {
                if (path.startsWith("/icon/")) return icon(path.substring(6));
                if (path.equals("/")) path = "/index.html";
                if (path.contains("..")) return notFound();
                String ext = path.substring(path.lastIndexOf('.') + 1);
                String mime = MIME.containsKey(ext) ? MIME.get(ext) : "application/octet-stream";
                InputStream in = getAssets().open("webroot" + path);
                WebResourceResponse r = new WebResourceResponse(mime, "utf-8", in);
                Map<String, String> h = new HashMap<>();
                h.put("Cache-Control", "no-store");
                r.setResponseHeaders(h);
                return r;
            } catch (Exception e) {
                return notFound();
            }
        }

        @Override
        public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest req) {
            Uri u = req.getUrl();
            if (HOST.equals(u.getHost())) return false;
            try {
                startActivity(new Intent(Intent.ACTION_VIEW, u));
            } catch (ActivityNotFoundException ignored) {
            }
            return true;
        }
    }

    private WebResourceResponse notFound() {
        return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found", null,
                new ByteArrayInputStream(new byte[0]));
    }

    private WebResourceResponse icon(String pkg) {
        byte[] png = icons.get(pkg);
        if (png == null) {
            try {
                Drawable d = getPackageManager().getApplicationIcon(pkg);
                int size = 96;
                Bitmap b = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888);
                Canvas c = new Canvas(b);
                d.setBounds(0, 0, size, size);
                d.draw(c);
                ByteArrayOutputStream out = new ByteArrayOutputStream();
                b.compress(Bitmap.CompressFormat.PNG, 100, out);
                b.recycle();
                png = out.toByteArray();
                icons.put(pkg, png);
            } catch (Exception e) {
                return notFound();
            }
        }
        return new WebResourceResponse("image/png", null, new ByteArrayInputStream(png));
    }

    // ------------------------------------------------------------------ JS bridge

    private class Bridge {
        /** Run a ctl.sh command through the module service; result goes to JS callback(code, stdout, stderr). */
        @JavascriptInterface
        public void ctl(String args, String callback) {
            if (args == null || callback == null || !CALLBACK.matcher(callback).matches()) return;
            if (!ARGS.matcher(args).matches()) {
                deliver(callback, 2, "");
                return;
            }
            pool.execute(() -> {
                int code;
                String out;
                try {
                    out = call(args);
                    code = out.startsWith("ERR ") ? 401 : 0;
                } catch (Exception e) {
                    out = "";
                    code = 503; // module service not running (usually needs a reboot)
                }
                deliver(callback, code, out);
            });
        }

        /** App names: [{packageName, appLabel}] */
        @JavascriptInterface
        public String labels(String json) {
            JSONArray res = new JSONArray();
            try {
                JSONArray arr = new JSONArray(json);
                PackageManager pm = getPackageManager();
                for (int i = 0; i < arr.length(); i++) {
                    String p = arr.optString(i);
                    try {
                        ApplicationInfo ai = pm.getApplicationInfo(p, 0);
                        JSONObject o = new JSONObject();
                        o.put("packageName", p);
                        o.put("appLabel", String.valueOf(pm.getApplicationLabel(ai)));
                        res.put(o);
                    } catch (Exception ignored) {
                    }
                }
            } catch (Exception ignored) {
            }
            return res.toString();
        }

        @JavascriptInterface
        public void setTheme(boolean light) {
            ui.post(() -> applyBars(light));
        }

        @JavascriptInterface
        public String version() {
            try {
                return getPackageManager().getPackageInfo(getPackageName(), 0).versionName;
            } catch (Exception e) {
                return "";
            }
        }
    }

    private void deliver(String callback, int code, String out) {
        String js = "typeof window." + callback + "==='function'&&window." + callback + "("
                + code + "," + JSONObject.quote(out) + ",\"\")";
        ui.post(() -> {
            if (web != null) web.evaluateJavascript(js, null);
        });
    }

    private static String call(String args) throws Exception {
        try (Socket s = new Socket()) {
            s.connect(new InetSocketAddress("127.0.0.1", PORT), 2000);
            s.setSoTimeout(180000);
            OutputStream o = s.getOutputStream();
            o.write((args + "\n").getBytes(StandardCharsets.UTF_8));
            o.flush();
            InputStream in = s.getInputStream();
            ByteArrayOutputStream buf = new ByteArrayOutputStream();
            byte[] b = new byte[8192];
            int n;
            while ((n = in.read(b)) > 0) buf.write(b, 0, n);
            return buf.toString("UTF-8").trim();
        }
    }
}
