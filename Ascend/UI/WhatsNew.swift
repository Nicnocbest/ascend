import SwiftUI
import UserNotifications

/// Zeigt nach einem Update genau einmal, was dazugekommen ist
struct WhatsNew: ViewModifier {
    /// Entsperrt, eingerichtet, und nichts anderes geht gerade auf
    var ready: Bool
    @Environment(AppStore.self) private var store
    @State private var open = false

    private static let version = "1.4", key = "newsSeen"

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $open) { WhatsNewView() }
            .task(id: ready) {
                guard ready, due else { return }
                // Erst die Startseite ankommen lassen
                try? await Task.sleep(for: .milliseconds(900))
                guard !Task.isCancelled else { return }
                UserDefaults.standard.set(Self.version, forKey: Self.key)
                open = true
            }
    }

    private var due: Bool {
        if Demo.isOn { return Demo.value("-open") == "news" }
        guard UserDefaults.standard.string(forKey: Self.key) != Self.version else { return false }
        // Wer heute erst anfängt, für den ist alles neu
        if store.data.startDay == store.today { UserDefaults.standard.set(Self.version, forKey: Self.key); return false }
        return true
    }
}

struct WhatsNewView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var allowed: UNAuthorizationStatus?

    private static let list = [
        ("Journey", "Links dein Start, rechts immer das neueste Foto. Tipp auf Augenringe, Haut oder Haare, dann geht es nah ran."),
        ("Mod Cut", "Haare, die jeden Tag ein Stück wachsen, und eine Karte für den Friseur."),
        ("Schlaf und „Werde ich krank?“", "Beides steht jetzt immer auf Home, mit einer eigenen Seite dahinter."),
        ("Training", "Aufwärmen mit der Strichfigur, Rekorde und alle alten Trainings. Deine neuen Scheiben sind schon drin."),
        ("Parfüm", "Steht auf Home und in der Mitteilung am Morgen. Abhaken geht direkt dort."),
        ("Dein Monat", "Am Monatsende ein Rückblick mit deinem eigenen Sternbild."),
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
        .task { allowed = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
    }

    /// Ohne Mitteilungen könnte Ascend sich morgens nicht melden, deshalb hier einmal fragen
    private var foot: some View {
        VStack(spacing: 4) {
            switch allowed {
            case .notDetermined:
                Text("Morgens deine Nacht, Foto, Kreatin und Parfüm, an Schultagen um 6:40. Abends, wann du ins Bett solltest.")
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
                Button("Alles klar") {
                    if allowed == .authorized { on() }
                    dismiss()
                }
                .buttonStyle(SolidButton())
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
