# Ascend für Android

Eine schlanke Fassung für Freunde. Die ganze Oberfläche steckt in `assets/index.html`, `MainActivity.java` gibt ihr Kamera, Stimme und Sicherung, `Reminder.java` meldet sich einmal am Tag. Ohne Internet-Berechtigung.

`build.sh` baut ohne Gradle. `probe.py` startet die App auf einem Emulator und prüft Kamera, Speichern, Erinnerung und Neustart (Workflow „APK“). Unterschrieben wird außerhalb vom Repo, immer mit demselben Schlüssel, sonst lässt sich ein Update nicht über die alte Fassung installieren. Vor jedem Update `versionCode` im Manifest erhöhen.
