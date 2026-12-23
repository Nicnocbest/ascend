import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var export: BackupFile?
    @State private var exporting = false
    @State private var importing = false
    @State private var message: String?
    @State private var oldPhoto = false

    private func bind<T>(_ k: WritableKeyPath<AppData, T>) -> Binding<T> {
        Binding(get: { store.data[keyPath: k] }, set: { v in store.update { $0[keyPath: k] = v } })
    }

    private func date(_ k: WritableKeyPath<AppData, Day>) -> Binding<Date> {
        Binding(get: { store.data[keyPath: k].date }, set: { v in store.update { $0[keyPath: k] = Day(v) } })
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink("Fitbit verbinden") { FitbitView() }
                    Button("Altes Foto von 2025") { oldPhoto = true }.foregroundStyle(.white)
                }
                Section("Erinnerungen") {
                    Toggle("Morgens Foto und Kreatin", isOn: remind(\.settings.morningReminder))
                    if store.data.settings.morningReminder {
                        DatePicker("Uhrzeit", selection: Binding(get: {
                            Calendar.current.date(from: DateComponents(hour: store.data.settings.reminderHour, minute: store.data.settings.reminderMinute)) ?? Date()
                        }, set: { d in
                            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
                            store.update { $0.settings.reminderHour = c.hour ?? 7; $0.settings.reminderMinute = c.minute ?? 0 }
                            Notifier.schedule(store.data.settings)
                        }), displayedComponents: .hourAndMinute)
                    }
                    Toggle("Sonntags Report und Seitenprofile", isOn: remind(\.settings.sundayReminder))
                }
                Section("Ziele") {
                    DatePicker("Dein Zieltag", selection: date(\.goalDay), displayedComponents: .date)
                    DatePicker("Letzter Haarschnitt", selection: date(\.settings.lastCut), displayedComponents: .date)
                    DatePicker("Mod Cut ab", selection: date(\.settings.modCut), displayedComponents: .date)
                    Stepper(value: bind(\.settings.creatineGrams), in: 0.5...10, step: 0.5) { Text("Kreatin: \(Num.de(store.data.settings.creatineGrams)) g") }
                }
                Section {
                    Toggle("Mit Face ID sperren", isOn: bind(\.settings.faceLock))
                } footer: {
                    Text("Fotos und Werte liegen nur auf diesem iPhone. Sie sind auch nicht im iCloud-Backup, deshalb mach ab und zu eine Sicherung.")
                }
                Section("Sicherung") {
                    Button("Sicherung speichern") {
                        do { export = try BackupFile(store); exporting = true } catch { message = "Die Sicherung ließ sich nicht erstellen." }
                    }
                    Button("Sicherung laden") { importing = true }
                }
                .foregroundStyle(.white)
            }
            .tint(Ink.gain)
            .scrollContentBackground(.hidden)
            .background(.black)
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
        }
        .sheet(isPresented: $oldPhoto) { ImportView(angle: .front) }
        .fileExporter(isPresented: $exporting, document: export, contentType: BackupFile.type, defaultFilename: "Ascend \(store.today.iso)") { r in
            if case .failure = r { message = "Die Sicherung wurde nicht gespeichert." }
            export = nil
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [BackupFile.type, .data]) { r in
            guard case let .success(u) = r else { return }
            do { try BackupFile.restore(u, into: store); message = "Sicherung geladen." } catch { message = "Das ist keine Ascend-Sicherung." }
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} }
    }

    private func remind(_ k: WritableKeyPath<AppData, Bool>) -> Binding<Bool> {
        Binding(get: { store.data[keyPath: k] }, set: { v in
            Task {
                let ok = v ? await Notifier.allow() : true
                store.update { $0[keyPath: k] = v && ok }
                Notifier.schedule(store.data.settings)
                if v && !ok { message = "Erlaub Mitteilungen in den iPhone-Einstellungen unter Ascend." }
            }
        })
    }
}

/// Fitbit über Apple Health. Wenn das gesperrt ist: Kurzbefehl oder von Hand.
struct FitbitView: View {
    var embedded = false
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @State private var sleep = 8.0
    @State private var pulse = 60.0
    @State private var typed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Google Health schreibt deine Fitbit-Werte in Apple Health, und Ascend liest sie dort.").foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 16) {
                    step(1, "Öffne Google Health und tippe oben links auf „Verbindungen“, dann „Apps und Dienste“ und „Apple Health“.")
                    step(2, "Tippe auf „Jetzt starten“ und „Alle Kategorien aktivieren“.")
                    step(3, "Komm zurück und verbinde Ascend.")
                }
                .padding(.top, 20)
                Button { Task { await health.connect(store) } } label: {
                    if health.status == .working { ProgressView().tint(.black) } else { Text(health.status == .connected ? "Nochmal abgleichen" : "Mit Apple Health verbinden") }
                }
                .buttonStyle(SolidButton()).padding(.top, 24).disabled(health.status == .working)

                switch health.status {
                case .connected:
                    let n = store.data.healthDays.count
                    Text("Verbunden. \(n) \(n == 1 ? "Tag" : "Tage") mit Werten geladen.").font(.body.weight(.semibold)).padding(.top, 16)
                case .empty:
                    Text("Apple Health hat noch keine Werte für Schlaf und Ruhepuls. Prüf Schritt 1 und 2 und gib Ascend in Apple Health unter „Teilen“ alle Leserechte.").padding(.top, 16).fixedSize(horizontal: false, vertical: true)
                case .blocked:
                    Text("Apple Health ist für diese Installation gesperrt. Das liegt am Programm, mit dem du die App installiert hast. Mit Impactor oder Xcode geht es, oder du nimmst den Kurzbefehl:").padding(.top, 16).fixedSize(horizontal: false, vertical: true)
                    shortcut.padding(.top, 14)
                default: EmptyView()
                }
                hand.padding(.top, 36)
            }
            .padding(.horizontal, embedded ? 0 : 24)
            .padding(.top, embedded ? 0 : 12)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(.black)
        .navigationTitle("Fitbit")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var shortcut: some View {
        VStack(alignment: .leading, spacing: 16) {
            step(1, "Kurzbefehle-App, neuer Kurzbefehl: „Health-Messungen suchen“, Typ Ruheherzfrequenz, letzte 60 Tage.")
            step(2, "Dahinter „Messwerte übernehmen“ von Ascend: Art Ruhepuls, Werte „Wert“, Beginn „Startdatum“.")
            step(3, "Das Gleiche für Schlafanalyse: Art Schlaf, Beginn „Startdatum“, Ende „Enddatum“.")
            step(4, "Unter Automation: Wenn Ascend geöffnet wird, diesen Kurzbefehl sofort ausführen.")
        }
        .font(.subheadline)
    }

    private var hand: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Oder von Hand für heute").font(.body.weight(.semibold))
            HStack(alignment: .top) {
                Stepper_(text: Num.hours(sleep), label: "Schlaf", size: 52, minus: { sleep = max(0, sleep - 0.25); typed = false }, plus: { sleep = min(16, sleep + 0.25); typed = false })
                Spacer()
                Stepper_(text: Num.de(pulse, 0), label: "Ruhepuls", size: 52, minus: { pulse = max(30, pulse - 1); typed = false }, plus: { pulse = min(140, pulse + 1); typed = false })
            }
            Button(typed ? "Eingetragen" : "Eintragen") {
                store.mergeHealth([store.today: HealthDay(sleep: sleep, restingHR: pulse)])
                typed = true
            }
            .buttonStyle(SolidButton(quiet: true)).disabled(typed)
        }
    }

    private func step(_ n: Int, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text("\(n)").font(.tall(24)).frame(width: 14, alignment: .leading)
            Text(t).fixedSize(horizontal: false, vertical: true)
        }
    }
}
