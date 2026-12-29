package de.nicnocc.ascend;

import android.Manifest;
import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.*;
import android.speech.tts.TextToSpeech;
import android.view.WindowManager;
import android.webkit.*;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** Zeigt die Oberfläche aus assets/index.html und gibt ihr, was eine Webseite allein nicht kann */
public class MainActivity extends Activity {
    static final String HOST = "appassets.androidplatform.net", HOME = "https://" + HOST + "/index.html";
    static final int CAMERA = 1, NOTES = 2, SAVE = 3, LOAD = 4;
    WebView web;
    PermissionRequest wanted;
    ValueCallback<Uri[]> chooser;
    TextToSpeech voice;
    boolean speaks;

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        web = new WebView(this);
        web.setBackgroundColor(0xFF000000);
        web.setOverScrollMode(WebView.OVER_SCROLL_NEVER);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        s.setTextZoom(100);
        web.setWebViewClient(new WebViewClient() {
            @Override public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
                if (HOST.equals(r.getUrl().getHost()) && "/index.html".equals(r.getUrl().getPath())) {
                    try { return new WebResourceResponse("text/html", "utf-8", getAssets().open("index.html")); } catch (IOException e) { /* fehlt, dann leer */ }
                }
                return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found", new HashMap<>(), new ByteArrayInputStream(new byte[0]));
            }
            @Override public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) { return !HOME.equals(r.getUrl().toString()); }
            @Override public boolean onRenderProcessGone(WebView v, RenderProcessGoneDetail d) { recreate(); return true; }
        });
        web.setWebChromeClient(new WebChromeClient() {
            @Override public void onPermissionRequest(PermissionRequest r) {
                if (!HOST.equals(r.getOrigin().getHost()) || !Arrays.asList(r.getResources()).contains(PermissionRequest.RESOURCE_VIDEO_CAPTURE)) { r.deny(); return; }
                if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) { r.grant(new String[]{PermissionRequest.RESOURCE_VIDEO_CAPTURE}); return; }
                wanted = r;
                requestPermissions(new String[]{Manifest.permission.CAMERA}, CAMERA);
            }
            @Override public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> done, FileChooserParams p) {
                if (chooser != null) chooser.onReceiveValue(null);
                chooser = done;
                try { startActivityForResult(new Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), LOAD); }
                catch (Exception e) { chooser = null; return false; }
                return true;
            }
        });
        web.addJavascriptInterface(new Bridge(), "Native");
        setContentView(web);
        web.loadUrl(HOME);
        voice = new TextToSpeech(this, st -> { if (st == TextToSpeech.SUCCESS) speaks = voice.setLanguage(Locale.GERMAN) >= TextToSpeech.LANG_AVAILABLE; });
        Reminder.plan(this);
    }

    class Bridge {
        @JavascriptInterface public void say(String t) { if (speaks) voice.speak(t, TextToSpeech.QUEUE_FLUSH, null, "a"); }
        @JavascriptInterface public void buzz(int ms) { getSystemService(Vibrator.class).vibrate(VibrationEffect.createOneShot(Math.max(1, Math.min(ms, 1000)), VibrationEffect.DEFAULT_AMPLITUDE)); }
        @JavascriptInterface public void awake(boolean on) {
            runOnUiThread(() -> { if (on) getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); else getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON); });
        }
        /** week: sieben Texte von Montag bis Sonntag, mit | getrennt. done: der Tag, an dem schon alles erledigt ist. */
        @JavascriptInterface public void remind(boolean on, int h, int m, String week, String done) {
            Reminder.prefs(MainActivity.this).edit().putBoolean("on", on).putInt("h", h).putInt("m", m).putString("week", week).putString("done", done).commit();
            Reminder.plan(MainActivity.this);
        }
        @JavascriptInterface public void askNotes() {
            if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED)
                runOnUiThread(() -> requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, NOTES));
        }
        /** Die Sicherung kommt in Stücken, sonst wird der Text mit vielen Fotos zu groß */
        @JavascriptInterface public boolean part(String text, boolean first) {
            try (FileOutputStream o = new FileOutputStream(new File(getCacheDir(), "sicherung"), !first)) { o.write(text.getBytes(StandardCharsets.UTF_8)); return true; } catch (IOException e) { return false; }
        }
        @JavascriptInterface public void save(String name) {
            runOnUiThread(() -> {
                try { startActivityForResult(new Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("application/json").putExtra(Intent.EXTRA_TITLE, name), SAVE); }
                catch (Exception e) { js("saved(false)"); }
            });
        }
    }

    void js(String code) { web.evaluateJavascript(code, null); }

    @Override public void onRequestPermissionsResult(int code, String[] p, int[] r) {
        boolean ok = r.length > 0 && r[0] == PackageManager.PERMISSION_GRANTED;
        if (code == CAMERA && wanted != null) { if (ok) wanted.grant(new String[]{PermissionRequest.RESOURCE_VIDEO_CAPTURE}); else wanted.deny(); wanted = null; }
        if (code == NOTES) js("notes(" + ok + ")");
    }

    @Override protected void onActivityResult(int code, int result, Intent d) {
        Uri u = result == RESULT_OK && d != null ? d.getData() : null;
        if (code == LOAD && chooser != null) { chooser.onReceiveValue(u == null ? null : new Uri[]{u}); chooser = null; }
        if (code == SAVE) {
            File f = new File(getCacheDir(), "sicherung");
            boolean ok = false;
            if (u != null) try (InputStream i = new FileInputStream(f); OutputStream o = getContentResolver().openOutputStream(u)) {
                byte[] buf = new byte[65536]; for (int n; (n = i.read(buf)) > 0; ) o.write(buf, 0, n); ok = true;
            } catch (Exception e) { ok = false; }
            f.delete();
            if (u != null) js("saved(" + ok + ")");
        }
    }

    @Override public void onBackPressed() { web.evaluateJavascript("back()", r -> { if (!"true".equals(r)) moveTaskToBack(true); }); }
    @Override protected void onPause() { super.onPause(); web.onPause(); }
    @Override protected void onResume() { super.onResume(); web.onResume(); js("window.wake&&wake()"); }
    @Override protected void onDestroy() { if (voice != null) voice.shutdown(); web.destroy(); super.onDestroy(); }
}
