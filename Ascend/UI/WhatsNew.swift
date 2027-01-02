import SwiftUI
import UserNotifications

/// Zeigt nach einem Update genau einmal, was dazugekommen ist
struct WhatsNew: ViewModifier {
    /// Entsperrt, eingerichtet, und nichts anderes geht gerade auf
    var ready: Bool
    @Environment(AppStore.self) private var store
    @State private var open = false
    /// Hier stand noch nie etwas Neues, also ist auch nach den Mitteilungen noch nie gefragt worden
    @State private var first = false

    private static let version = "1.14", key = "newsSeen"

    /// Wer gerade erst anfängt, für den ist alles neu
    static func skip() { UserDefaults.standard.set(version, forKey: key) }

    func body(content: Content) -> some View {
        content
            // [first], sonst merkt das Blatt sich den Wert von vorhin
            .sheet(isPresented: $open) { [first] in WhatsNewView(first: first) }
            .task(id: ready) {
                guard ready, due else { return }
                // Erst die Startseite ankommen lassen
                try? await Task.sleep(for: .milliseconds(900))
                guard !Task.isCancelled else { return }
                first = UserDefaults.standard.string(forKey: Self.key) == nil
                Self.skip()
                open = true
            }
    }

    private var due: Bool {
        if Demo.isOn { return Demo.value("-open") == "news" }
        return UserDefaults.standard.string(forKey: Self.key) != Self.version
    }
}

struct WhatsNewView: View {
    var first: Bool
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var allowed: UNAuthorizationStatus?

    private static let list = [
        ("Gesichtsmassage am Morgen", "Nach dem Eincremen führt dich Ascend durch sechs Griffe: Schlüsselbein, Hals, Kinn, Wangen, Augen und nochmal Hals."),
        ("Nachts zählt zum Tag davor", "Training und Handstand bis sieben Uhr morgens gehören noch zum Abend. Trainierst du spät, kommt danach gleich die ganze Pflege mit Zähneputzen."),
        ("Handstand im Training", "Er steht jetzt ganz oben in deinem Plan. Training starten beginnt damit, danach geht es direkt mit den Übungen weiter."),
        ("Deine neuen Produkte", "Abends kommen Zahnseidesticks und die weiße Zahnpasta dran, morgens die normale. An Waschtagen ersetzt die Lockencreme das Sea Salt Spray."),
        ("Körperbilder mit Grand Reveal", "In Journey wählst du deine Startbilder. Jeden Monat führt dich die Kamera in genau dieselben Posen und löst selbst aus. Danach siehst du Alt gegen Neu."),
        ("Mehr oberer Rücken und Unterarme", "Nach jedem Training Y-Heben im Liegen, damit du gerader stehst. Am Rückentag kommen Unterarm-Curls dazu."),
        ("Gesichtsfoto ist freiwillig", "Es steht jetzt ganz unten, ohne Erinnerung und ohne Haken. In den Einstellungen kannst du es wieder täglich machen."),
        ("Neuer Tab: Food", "Essen scannen oder eintippen. Ascend zeigt dir das Eiweiß und was es dir fürs Training bringt. Dein Kreatin-Becher wird erkannt."),
        ("Deine Statistik", "Jeden Tag ein Kästchen, trainierte Tage in Rot. Für jeden Monat und fürs ganze Jahr, mit einem Tipp als Bild in Fotos."),
        ("Handstand und Elbow Lever", "Jeden Tag ein paar Minuten, Stufe für Stufe bis zum 2. August: Handstand, Handstand-Push-up und aus dem Elbow Lever in den Handstand."),
        ("Links und Rechts stimmen", "Fotos von der Seite liegen jetzt dort, wo sie hingehören, auch deine alten. Beim Aufnehmen merkt Ascend, wenn du dich zur falschen Seite drehst."),
        ("Näher dran", "Fotos von der Seite zeigen deinen Kopf groß und kaum noch Hintergrund."),
        ("Kopf-Scan ist raus", "Der Scan mit dem Hologramm ist weg. Journey zeigt wieder nur deine Fotos, dein Haarziel und deine Kraft."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Neu in Ascend").font(.largeTitle.weight(.bold)).padding(.top, 30).padding(.bottom, 14).accessibilityAddTraits(.isHeader)
                ForEach(Self.list, id: \.0) { title, text in
                    Hairline()
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.body.weight(.semibold))
                        Text(text).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
                Hairline()
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        .background(.black)
        .presentationDragIndicator(.visible)
        .task {
            // Schon einmal gefragt: Dann bleibt alles so, wie du es eingestellt hast
            guard first else { return }
            allowed = await Notifier.status()
            // Erlaubt ist es schon. Dann gehen sie auch an, wenn du das Blatt nur wegwischst.
            if allowed == .authorized { on() }
        }
    }

    /// Ohne Mitteilungen könnte Ascend sich morgens nicht melden, deshalb hier einmal fragen
    private var foot: some View {
        VStack(spacing: 4) {
            switch allowed {
            case .notDetermined:
                Text("Morgens deine Nacht und was ansteht, später das Foto. Abends, wann du ins Bett solltest.")
                    .font(.footnote).foregroundStyle(Ink.soft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
                Button("Mitteilungen einschalten") {
                    Task {
                        if await Notifier.allow() { on() }
                        dismiss()
                    }
                }
                .buttonStyle(SolidButton())
                later("Später")
            case .denied:
                Text("Mitteilungen sind für Ascend ausgeschaltet. Damit es sich morgens melden kann, erlaub sie in den iPhone-Einstellungen.")
                    .font(.footnote).foregroundStyle(Ink.soft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
                Button("Einstellungen öffnen") {
                    if let u = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(u) }
                    dismiss()
                }
                .buttonStyle(SolidButton())
                later("Lieber nicht")
            default:
                Button("Alles klar") { dismiss() }.buttonStyle(SolidButton())
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(.black)
        .overlay(alignment: .top) {
            LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom).frame(height: 28).offset(y: -28).allowsHitTesting(false)
        }
    }

    /// Die Erinnerungen hat er sich gewünscht, deshalb gehen sie mit der Erlaubnis gleich an
    private func on() {
        store.update { d in
            d.settings.morningReminder = true
            d.settings.sundayReminder = true
            d.settings.bedtime = true
            // 7 Uhr war nur die Voreinstellung. So bleibt vor der Schule Zeit für alles, und Parfüm meldet sich um 7:05 nochmal.
            if (d.settings.reminderHour, d.settings.reminderMinute) == (7, 0) { (d.settings.reminderHour, d.settings.reminderMinute) = (6, 40) }
        }
        Notifier.schedule(store.data)
    }

    private func later(_ name: String) -> some View {
        Button(name) { dismiss() }.font(.subheadline).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(RowButton())
    }
}
