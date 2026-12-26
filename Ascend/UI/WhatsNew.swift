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

    private static let version = "1.8", key = "newsSeen"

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
        ("Handyzeit", "TikTok und Co. gehen erst auf, wenn du Minuten zahlst: 90 am Tag, nach dem Training 60 mehr. Der neue Tab ist ganz rechts."),
        ("Nicken statt tippen", "Im Training fragt dich die Stimme „Geschafft?“. Du nickst, und der Satz steht drin. Kopfschütteln zieht eine Wiederholung ab."),
        ("Dein Kopf als Hologramm", "Die Face-ID-Kamera tastet deinen Kopf ab, und Ascend baut ihn aus Lichtpunkten. Du findest ihn unter Journey."),
        ("Wecker ohne Schlummern", "Er klingelt auch bei Stumm und „Nicht stören“. Ruhe ist erst, wenn du deine Hose und im Bad den Reiniger gescannt hast. Du findest ihn unter Schlaf."),
        ("Sonnenaufgang im Zimmer", "Verbinde deine WiZ-Lampe. Sie wird 20 Minuten vor dem Wecker langsam hell, und er hört erst auf, wenn sie leuchtet."),
        ("Mitesser auch auf der Stirn", "Ascend zählt jetzt die kleinen Huckel auf Stirn, Nase und Kinn. Sind es viele, startet unter Haut ein Plan über zwölf Wochen."),
        ("Haltung misst von allein", "AirPods rein, fertig. Auch wenn du andere Apps benutzt."),
        ("Stimme im Training", "Mit Kopfhörern hörst du Übung, Gewicht und wann die Pause vorbei ist."),
        ("Level und Serien", "Jeder Haken bringt Höhenmeter, vom Drachenfels bis zum Mount Everest."),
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
