"""Startet die App auf dem Emulator und prüft, was nur dort geht: Kamera, Speichern, Erinnerung, Sicherung, Neustart."""
import json, os, subprocess, sys, time, urllib.request
import websocket
apk, out = sys.argv[1:3]; os.makedirs(out, exist_ok=True); PKG = "de.nicnocc.ascend"; bad = []
def adb(*a, raw=False):
    r = subprocess.run(["adb", *a], capture_output=True).stdout
    return r if raw else r.decode(errors="replace")
def shot(n): time.sleep(1); open(f"{out}/{n}.png", "wb").write(adb("exec-out", "screencap", "-p", raw=True))
def check(ok, what): print("ok  " if ok else "FEHLT", what); ok or bad.append(what)
def page():
    for _ in range(40):
        pid = adb("shell", "pidof", PKG).strip()
        if pid:
            adb("forward", "tcp:9222", f"localabstract:webview_devtools_remote_{pid}")
            try:
                t = json.load(urllib.request.urlopen("http://127.0.0.1:9222/json", timeout=5))
                if t: return websocket.create_connection(t[0]["webSocketDebuggerUrl"], timeout=30, suppress_origin=True)
            except Exception: pass
        time.sleep(1)
    raise SystemExit("Seite nicht erreichbar\n" + adb("logcat", "-d", "-t", "80", "*:E"))
def js(code):
    ws.send(json.dumps({"id": 1, "method": "Runtime.evaluate", "params": {"expression": code, "awaitPromise": True, "returnByValue": True, "userGesture": True}}))
    while True:
        r = json.loads(ws.recv())
        if r.get("id") == 1:
            e = r["result"].get("exceptionDetails")
            return ("FEHLER", e["exception"].get("description")) if e else r["result"]["result"].get("value")
print(adb("install", "-r", apk))
adb("root"); time.sleep(3); adb("wait-for-device")
adb("shell", "am", "start", "-W", "-n", f"{PKG}/.MainActivity"); ws = page(); time.sleep(2)
check(js("!!window.Native && !S.on"), "Oberfläche läuft"); shot("1-start")
js('$("#name").value="Probe";act.intro();act.gear("db");act.gear("pull");act.intro();S.set.time="16:00";act.rem()'); time.sleep(2); shot("2-mitteilung")
adb("shell", "pm", "grant", PKG, "android.permission.POST_NOTIFICATIONS"); adb("shell", "input", "keyevent", "4"); time.sleep(1)
js("S.set.rem=true;act.intro()"); check(js("S.on"), "Eingerichtet"); shot("3-home")
check(PKG in adb("shell", "dumpsys", "alarm") and "de.nicnocc.ascend.FIRE" in adb("shell", "dumpsys", "alarm"), "Erinnerung ist geplant")
adb("shell", "am", "broadcast", "-a", PKG + ".FIRE", "-n", f"{PKG}/.Reminder"); time.sleep(2)
check("Foto" in adb("shell", "dumpsys", "notification", "--noredact").split("NotificationRecord", 1)[-1], "Mitteilung kommt an")
adb("shell", "cmd", "statusbar", "expand-notifications"); shot("4-mitteilung"); adb("shell", "cmd", "statusbar", "collapse"); time.sleep(1)
js("act.cam()"); time.sleep(3); shot("5-erlaubnis")
adb("shell", "pm", "grant", PKG, "android.permission.CAMERA"); adb("shell", "input", "keyevent", "4"); time.sleep(1)
js("shut();act.cam()"); time.sleep(5); check(js("!!(cam&&cam.s&&$('#v').videoWidth)"), "Kamera zeigt etwas"); shot("6-kamera")
js("snap()"); time.sleep(6); js("keep()"); time.sleep(1); check(js("S.photos.length") == 1, "Foto gespeichert")
js('act.go("pull")'); time.sleep(2); shot("7-aufwaermen"); js("ready()"); shot("8-satz"); js("setDone(5)"); shot("9-pause"); js("finish()"); shot("10-fertig"); js("shut()")
js("backup()"); time.sleep(3); check("documentsui" in adb("shell", "dumpsys", "activity", "top").lower(), "Sicherung fragt nach dem Ort"); shot("11-sicherung")
adb("shell", "input", "keyevent", "4"); time.sleep(1)
adb("shell", "am", "force-stop", PKG); adb("shell", "am", "start", "-W", "-n", f"{PKG}/.MainActivity"); ws = page(); time.sleep(2)
check(js("S.on&&S.log.length==1&&S.photos.length==1"), "Nach dem Neustart ist alles da")
check((js("pic.get(S.photos[0]).then(v=>v.length)") or 0) > 5000, "Das Foto auch"); js('act.tab("way")'); shot("12-journey")
js('act.tab("home")'); adb("shell", "input", "keyevent", "4"); time.sleep(1)
crash = adb("logcat", "-d", "-b", "crash"); check(PKG not in crash, "Kein Absturz"); print(crash[-1500:] if PKG in crash else "")
sys.exit(len(bad))
