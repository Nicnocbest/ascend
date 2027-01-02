import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    /// Was iOS zu Mitteilungen sagt. nil: noch nicht nachgesehen
    @State private var allowed: UNAuthorizationStatus?
    @State private var export: BackupFile?
    @State private var exporting = false
    @State private var importing = false
    /// Ausgesuchte Sicherung, die noch auf dein Ja wartet
    @State private var found: BackupFile.Content?
    @State private var message: String?
    @State private var oldPhoto = false
    @State private var care = false
    @State private var nodding = false
    /// Nur für Bilder aus dem Simulator
    @State private var quiet = Demo.value("-quiet") != nil

    private func bind<T>(_ k: WritableKeyPath<AppData, T>) -> Binding<T> {
        Binding(get: { store.data[keyPath: k] }, set: { v in store.update { $0[keyPath: k] = v } })
    }

    private func date(_ k: WritableKeyPath<AppData, Day>) -> Binding<Date> {
        Binding(get: { store.data[keyPath: k].date }, set: { v in store.update { $0[keyPath: k] = Day(v) } })
    }

    var body: some View {
        NavigationStack {
            List {
                if Demo.value("-part") == nil { plan }
                reminders
                goals
                safety
                about
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(26)
            .contentMargins(.top, 6, for: .scrollContent)
            .environment(\.defaultMinListRowHeight, 56)
            .tint(Ink.gain)
            .scrollContentBackground(.hidden)
            .background(.black)
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } } }
            .navigationDestination(isPresented: $quiet) { QuietPage() }
            // Auch nach der Rückkehr aus den iPhone-Einstellungen
            .task(id: phase) { allowed = Demo.isOn && Demo.value("-remind") != "ask" ? .authorized : await Notifier.status() }
            // Speichern hängt innen, Laden außen. An derselben Ansicht kommen sich zwei Dateidialoge in die Quere.
            .fileExporter(isPresented: $exporting, document: export, contentType: BackupFile.type, defaultFilename: "Ascend \(store.today.iso)") { r in
                if case .failure = r { say("Die Sicherung wurde nicht gespeichert.") } else { BackupFile.done(store) }
                export = nil
            }
            .alert("Sicherung laden?", isPresented: Binding(get: { found != nil }, set: { if !$0 { found = nil } }), presenting: found) { c in
                Button("Laden", role: .destructive) { load(c) }
                Button("Abbrechen", role: .cancel) {}
            } message: { c in
                Text(inside(c))
            }
        }
        .sheet(isPresented: $oldPhoto) { ImportView(angle: .front) }
        .sheet(isPresented: $care) { CareSetup() }
        .fullScreenCover(isPresented: $nodding) { NodTryView() }
        .onAppear { if Demo.nods == "try" { nodding = true } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [BackupFile.type, .data]) { r in
            guard case let .success(u) = r else { return }
            guard let c = try? BackupFile.read(u) else { say("Das ist keine Ascend-Sicherung."); return }
            // Auf einem frischen iPhone gibt es nichts zu verlieren
            if store.data.sessions.isEmpty && store.data.faces.isEmpty { load(c) } else { later { found = c } }
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} }
    }

    private func inside(_ c: BackupFile.Content) -> String {
        let photos = c.photos.count == 1 ? "1 Foto" : "\(c.photos.count) Fotos"
        return "Darin: \(trainings(c.data.sessions.count)) und \(photos). Das ersetzt alles, was jetzt in Ascend steht."
    }

    /// Erst wenn der Dateidialog ganz weg ist, sonst geht der Hinweis unter
    private func later(_ run: @escaping @MainActor () -> Void) {
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            run()
        }
    }

    private func say(_ text: String) { later { message = text } }

    private func load(_ c: BackupFile.Content) {
        do { try BackupFile.restore(c, into: store) } catch { say("Die Sicherung ließ sich nicht laden. Ist auf dem iPhone noch Platz?"); return }
        say("Sicherung geladen.")
        // Auf einem neuen iPhone weiß iOS noch nichts von den Erinnerungen
        let s = store.data.settings
        if s.morningReminder || s.sundayReminder || s.bedtime == true { Task { if await Notifier.allow() { Notifier.schedule(store.data) } } }
    }

    // MARK: Dein Plan

    private var plan: some View {
        Section {
            NavigationLink { WeekPage() } label: { SettingsRow(title: "Deine Woche", value: trainings(perWeek)) }
                .accessibilityLabel("Deine Woche").accessibilityValue(trainings(perWeek))
            NavigationLink { PlatesPage() } label: { SettingsRow(title: "Deine Scheiben", value: "bis \(Num.with(Rack.full, "kg")) pro Seite") }
                .accessibilityLabel("Deine Scheiben").accessibilityValue("Bis \(Num.with(Rack.full, "kg")) pro Seite")
            NavigationLink { PlatesPage(place: .dad) } label: { SettingsRow(title: "Scheiben bei Papa", value: Rack.dad.isEmpty ? "eintragen" : "bis \(Num.with(Rack.dad.reduce(0, +), "kg")) pro Seite") }
                .accessibilityLabel("Scheiben bei Papa").accessibilityValue(Rack.dad.isEmpty ? "Noch keine" : "Bis \(Num.with(Rack.dad.reduce(0, +), "kg")) pro Seite")
            Toggle(isOn: Binding(get: { store.data.settings.coach != false }, set: { v in store.update { $0.settings.coach = v ? nil : false } })) { two("Stimme im Training", "Übung, Gewicht und Pausen im Ohr") }
            if store.data.settings.coach != false {
                Toggle(isOn: Binding(get: { store.data.settings.nod != false }, set: { v in store.update { $0.settings.nod = v ? nil : false } })) { two("Nicken statt tippen", "Die Stimme fragt, du nickst") }
                if store.data.settings.nod != false {
                    Button { nodding = true } label: { SettingsRow(title: "Nicken ausprobieren") }.accessibilityLabel("Nicken ausprobieren")
                }
            }
            NavigationLink { FitbitView() } label: { SettingsRow(title: linked ? "Fitbit" : "Fitbit verbinden", value: fitbit) }
                .accessibilityLabel(linked ? "Fitbit" : "Fitbit verbinden").accessibilityValue(fitbit)
            Button { care = true } label: { SettingsRow(title: "Pflege", value: store.data.care == nil ? "einrichten" : "ändern") }
                .accessibilityLabel("Pflege")
            NavigationLink { AvoidView() } label: { SettingsRow(title: "Was du isst", value: store.data.avoid == nil ? "alles" : "nicht alles") }
                .accessibilityLabel("Was du isst")
            Button { oldPhoto = true } label: { SettingsRow(title: "Altes Foto von 2025", value: hasOld ? "ändern" : "wählen") }
                .accessibilityLabel("Altes Foto von 2025")
        }
        .quietRows()
    }

    private var perWeek: Int { store.data.week.filter(\.trains).count }

    private func trainings(_ n: Int) -> String { n == 1 ? "1 Training" : "\(n) Trainings" }

    private var linked: Bool { health.status == .connected }

    private var fitbit: String {
        switch health.status {
        case .connected: return "verbunden"
        case .blocked: return "gesperrt"
        default: return ""
        }
    }

    private var hasOld: Bool { store.data.faces.contains { !$0.guided && $0.angle == .front } }

    // MARK: Ziele

    private var goals: some View {
        Section {
            SettingsTitle("Ziele")
            DatePicker("Dein Zieltag", selection: date(\.goalDay), in: (max(store.today, store.data.startDay) + 1).date..., displayedComponents: .date)
            DatePicker(ModCut.lines, selection: date(\.settings.hairGoal), displayedComponents: .date)
            DatePicker("Letzter Haarschnitt", selection: date(\.settings.lastCut), displayedComponents: .date)
            Stepper(value: bind(\.settings.creatineGrams), in: 0.5...10, step: 0.5) { Text("Kreatin: \(Num.with(store.data.settings.creatineGrams, "g"))") }
        }
        .quietRows()
    }

    // MARK: Erinnerungen

    private var reminders: some View {
        Section {
            SettingsTitle("Erinnerungen")
            if allowed == .denied || allowed == .notDetermined { silent }
            NavigationLink { WakeView() } label: { two("Wecker", Wake.line(store.data, now: Demo.now)) }
            Toggle(isOn: remind(\.settings.morningReminder)) { two("Morgens", News.words(store.data, store.today)) }
            if store.data.settings.morningReminder { mornings }
            Toggle(isOn: ask({ $0.settings.bedtime == true }) { $0.settings.bedtime = $1 ? true : nil }) { two("Abends", "45 Minuten bevor du ins Bett solltest") }
            Toggle(isOn: remind(\.settings.nightNews)) { two("Wie die Nacht war", "Sobald sie morgens da ist") }
            Toggle(isOn: remind(\.settings.sickNews)) { two("Wenn ich krank werden könnte", "Sobald dein Ruhepuls auffällig ist") }
            Toggle(isOn: remind(\.settings.sundayReminder)) { two("Sonntags", "Statistik und Seitenprofile") }
            Toggle(isOn: remind(\.settings.hairNews)) { two("Haare", "Nacken und Pony alle 4 Wochen, Friseur") }
        }
        .quietRows()
    }

    /// Mit der Fitbit kommt sie, sobald du wach bist. Die Uhrzeit ist dann nur noch das Spätestens vor der Schule.
    @ViewBuilder private var mornings: some View {
        let waits = News.waits(store.data)
        Toggle(isOn: remind(\.settings.whenAwake)) { two("Erst wenn ich wach bin", "Das merkt Ascend an deiner Fitbit") }
        DatePicker(waits ? "An Schultagen spätestens" : "An Schultagen", selection: time(free: false), displayedComponents: .hourAndMinute)
        if !waits { DatePicker("Wochenende und Ferien", selection: time(free: true), displayedComponents: .hourAndMinute) }
        Toggle(isOn: remind(\.settings.perfume)) { two("Parfüm", "\(News.later) Minuten später nochmal, falls offen") }
        Toggle(isOn: Binding(get: { store.data.settings.dailyFace != false }, set: { v in store.update { $0.settings.dailyFace = v }; Notifier.schedule(store.data) })) { two("Jeden Tag ein Gesichtsfoto", "Mit Erinnerung und Haken auf Home") }
        if store.data.settings.dailyFace != false {
            DatePicker(selection: photoTime, displayedComponents: .hourAndMinute) { two("Foto an Schultagen", "Sonst eine Stunde nach dem Aufstehen") }
        }
        NavigationLink { QuietPage() } label: { SettingsRow(title: "Auch bei „Nicht stören“") }
            .accessibilityLabel("Auch bei Nicht stören")
    }

    private var photoTime: Binding<Date> {
        Binding(get: {
            let t = News.photoTime(store.data.settings)
            return Calendar.current.date(from: DateComponents(hour: t.hour, minute: t.minute)) ?? Date()
        }, set: { v in
            let c = Calendar.current.dateComponents([.hour, .minute], from: v)
            store.update { $0.settings.photoWork = Double(c.hour ?? 16) + Double(c.minute ?? 0) / 60 }
            Notifier.schedule(store.data)
        })
    }

    /// Ohne Erlaubnis bleibt alles hier drunter stumm, deshalb steht das ganz oben
    private var silent: some View {
        let never = allowed == .notDetermined
        return Button {
            if never {
                Task { if await Notifier.allow() { Notifier.schedule(store.data) }; allowed = await Notifier.status() }
            } else if let u = URL(string: UIApplication.openNotificationSettingsURLString) {
                openURL(u)
            }
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(never ? "Mitteilungen erlauben" : "Mitteilungen sind aus").font(.body.weight(.semibold))
                    Text(never ? "Sonst kann sich Ascend nicht bei dir melden." : "Tipp hier und schalte sie für Ascend ein.").font(.subheadline)
                }
                Spacer(minLength: 8)
                Image(systemName: never ? "bell" : "arrow.up.forward").font(.system(size: 17, weight: .semibold))
            }
            .foregroundStyle(.black)
            .padding(18)
            .background(.white, in: .rect(cornerRadius: 24))
            .contentShape(.rect)
        }
        .buttonStyle(RowButton())
        .padding(.vertical, 10)
        .listRowSeparator(.hidden)
    }

    private func time(free: Bool) -> Binding<Date> {
        Binding(get: {
            let t = News.time(store.data, free: free, today: store.today)
            return Calendar.current.date(from: DateComponents(hour: t.hour, minute: t.minute)) ?? Date()
        }, set: { v in
            let c = Calendar.current.dateComponents([.hour, .minute], from: v), h = c.hour ?? 7, m = c.minute ?? 0
            store.update { d in
                if free { (d.settings.weekendHour, d.settings.weekendMinute) = (h, m) } else { (d.settings.reminderHour, d.settings.reminderMinute) = (h, m) }
            }
            Notifier.schedule(store.data)
        })
    }

    private func two(_ title: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
            Text(note).font(.subheadline).foregroundStyle(Ink.soft)
        }
    }

    // MARK: Sicherheit

    private var safety: some View {
        Section {
            SettingsTitle("Deine Daten")
            Toggle("Mit Face ID sperren", isOn: bind(\.settings.faceLock))
            Button {
                do { export = try BackupFile(store); exporting = true } catch { message = "Die Sicherung ließ sich nicht erstellen." }
            } label: { SettingsRow(title: "Sicherung speichern", icon: "square.and.arrow.up") }
                .accessibilityLabel("Sicherung speichern")
            Button { importing = true } label: { SettingsRow(title: "Sicherung laden", icon: "square.and.arrow.down") }
                .accessibilityLabel("Sicherung laden")
            Text("Fotos und Werte liegen nur auf diesem iPhone, auch nicht im iCloud-Backup. Einen Tag bevor Ascend abläuft, erinnert es dich ans Sichern.")
                .font(.footnote).foregroundStyle(Ink.soft).padding(.vertical, 4)
        }
        .quietRows()
    }

    // MARK: Version

    private var about: some View {
        Section {
            NavigationLink { ScienceView() } label: { SettingsRow(title: "Was die Studien sagen") }
                .accessibilityLabel("Was die Studien sagen")
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("Ascend \(Install.version)").font(.body.weight(.semibold))
                    Spacer()
                    if let end = Install.ends { Text(Expiry.text(end, now: Date())).foregroundStyle(Expiry.soon(end, now: Date()) ? .white : Ink.soft) }
                }
                if Install.ends != nil {
                    Text("Danach steckst du das iPhone an den PC und öffnest „Ascend installieren“. Deine Daten bleiben da.")
                        .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
        }
        .quietRows()
    }

    private func remind(_ k: WritableKeyPath<AppData, Bool>) -> Binding<Bool> { ask({ $0[keyPath: k] }) { $0[keyPath: k] = $1 } }

    /// Noch nie umgestellt heißt an
    private func remind(_ k: WritableKeyPath<AppData, Bool?>) -> Binding<Bool> { ask({ $0[keyPath: k] ?? true }) { $0[keyPath: k] = $1 } }

    /// Schalter, der beim Einschalten erst iOS um Erlaubnis fragt
    private func ask(_ get: @escaping (AppData) -> Bool, _ set: @escaping (inout AppData, Bool) -> Void) -> Binding<Bool> {
        Binding(get: { get(store.data) }, set: { v in
            Task {
                let ok = v ? await Notifier.allow() : true
                store.update { set(&$0, v && ok) }
                Notifier.schedule(store.data)
                allowed = await Notifier.status()
                if v && !ok { message = "Erlaub Mitteilungen in den iPhone-Einstellungen unter Ascend." }
            }
        })
    }
}

private extension View {
    /// Zeilen ohne Kasten, nur mit feinen Linien wie im Rest der App
    func quietRows() -> some View {
        listRowBackground(Color.black)
            .listRowSeparatorTint(Ink.line)
            .listRowInsets(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
    }
}

private struct SettingsTitle: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader).listRowSeparator(.hidden, edges: .top)
    }
}

/// Titel links, Stand oder Zeichen rechts
private struct SettingsRow: View {
    var title: String
    var value = ""
    var icon = ""

    var body: some View {
        HStack(spacing: 12) {
            Text(title).foregroundStyle(.white)
            Spacer(minLength: 8)
            if !value.isEmpty { Text(value).foregroundStyle(Ink.soft) }
            if !icon.isEmpty { Image(systemName: icon).font(.system(size: 17)).foregroundStyle(Ink.soft) }
        }
        .contentShape(.rect)
    }
}

/// Deine Woche in den Einstellungen
private struct WeekPage: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Text("Brust und Rücken wechseln sich ab, Arme und Bauch sind immer dabei.").foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                WeekEditor()
            }
            .padding(24)
        }
        .scrollIndicators(.hidden)
        .background(.black)
        .navigationTitle("Deine Woche")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Damit die Mitteilungen auch bei „Nicht stören“ ankommen. Das kann nur das iPhone selbst erlauben, eine App darf es nicht umstellen.
struct QuietPage: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Ist „Nicht stören“ an, hält dein iPhone alle Mitteilungen zurück. Einmal erlauben, dann kommt Ascend immer durch.")
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.bottom, 18)
                step(1, "Öffne die iPhone-Einstellungen und tippe auf „Fokus“, dann auf „Nicht stören“.")
                step(2, "Tippe auf „Apps“. Es muss „Mitteilungen erlauben von“ gewählt sein.")
                step(3, "Tippe auf „Hinzufügen“, wähle Ascend und dann „Fertig“.")
                step(4, "Benutzt du nachts den Fokus „Schlafen“, mach dort dasselbe.")
                Button("Einstellungen öffnen") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(SolidButton()).padding(.top, 24)
                ProbeButton().padding(.top, 10)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Der Knopf öffnet die Seite von Ascend. Geh dort oben links zurück, bis du „Fokus“ siehst.")
                    Text("Geweckt wirst du trotzdem nicht: Solange deine Fitbit dich nicht wach meldet, bleibt Ascend an freien Tagen stumm.")
                    Text("Wisch Ascend nicht aus der App-Übersicht weg. Sonst startet iOS es morgens nicht von allein.")
                }
                .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            }
            .padding(24)
        }
        .scrollIndicators(.hidden)
        .background(.black)
        .navigationTitle("Nicht stören")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func step(_ n: Int, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text("\(n)").font(.tall(30)).frame(width: 16, alignment: .leading)
            Text(t).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 13)
        .overlay(alignment: .top) { Hairline() }
        .accessibilityElement(children: .combine)
    }
}

/// Fitbit über Apple Health. Wenn das gesperrt ist: von Hand.
struct FitbitView: View {
    /// Teil der Einführung, die Überschrift steht dann schon da
    var embedded = false
    @Environment(AppStore.self) private var store
    @Environment(HealthService.self) private var health
    @State private var sleep = 8.0
    @State private var pulse = 60.0
    @State private var typed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if health.status == .connected { linked } else { guide }
                if !embedded { hand.padding(.top, 34) }
            }
            .padding(.horizontal, embedded ? 0 : 24)
            .padding(.top, embedded ? 0 : 12)
            .padding(.bottom, 32)
            .animation(.snappy, value: health.status)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .background(.black)
        .navigationTitle("Fitbit")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { fill() }
        .onChange(of: health.status) { fill() }
        .sensoryFeedback(.success, trigger: health.status) { _, now in now == .connected }
    }

    /// Von Hand geht es bei den Werten los, die schon da sind. Sonst würde „Eintragen“ den echten Puls mit 60 überschreiben.
    private func fill() {
        guard !typed, let h = store.data.health[store.today.iso] else { return }
        if let v = h.sleep { sleep = v }
        if let v = h.restingHR { pulse = v.rounded() }
    }

    // MARK: So geht es

    private var guide: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Google Health schreibt deine Fitbit-Werte in Apple Health, und Ascend liest sie dort.").foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 0) {
                step(1, "Öffne Google Health und tippe oben links auf „Verbindungen“, dann „Apps und Dienste“ und „Apple Health“.")
                step(2, "Tippe auf „Jetzt starten“ und „Alle Kategorien aktivieren“.")
                step(3, "Komm zurück und verbinde Ascend. Schalte alle Leserechte ein. Fragt dein iPhone, wie weit zurück, nimm alle Daten.")
            }
            .padding(.top, 18)
            Button { Task { await health.connect(store) } } label: {
                if health.status == .working { ProgressView().tint(.black) } else { Text("Mit Apple Health verbinden") }
            }
            .buttonStyle(SolidButton()).disabled(health.status == .working).padding(.top, 24)
            if !trouble.isEmpty { Text(trouble).fixedSize(horizontal: false, vertical: true).padding(.top, 16) }
            Text("Steht „Apple Health“ dort nicht, geht es mit deinem Google-Konto nicht: Google verlangt dafür ein Konto für Erwachsene. Dann stellst du Schlaf und Puls einfach morgens selbst ein.")
                .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        }
    }

    private var trouble: String {
        switch health.status {
        case .empty: return "Apple Health hat noch keine Werte für Schlaf und Ruhepuls. Prüf Schritt 1 und 2 und gib Ascend in Apple Health unter „Teilen“ alle Leserechte."
        case .blocked: return "Apple Health ist für diese Installation nicht freigeschaltet. Das hängt vom Programm ab, mit dem Ascend aufgespielt wurde. Bis dahin kannst du die Werte von Hand eintragen."
        default: return ""
        }
    }

    private func step(_ n: Int, _ t: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text("\(n)").font(.tall(30)).frame(width: 16, alignment: .leading)
            Text(t).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 13)
        .overlay(alignment: .top) { Hairline() }
        .accessibilityElement(children: .combine)
    }

    // MARK: Verbunden

    private var linked: some View {
        let nights = store.data.health.values.filter { $0.sleep != nil || $0.restingHR != nil }.count
        let last = store.data.healthDays.last { $0.value.sleep != nil || $0.value.restingHR != nil }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.black).frame(width: 34, height: 34).background(.white, in: .circle)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Verbunden").font(.title3.weight(.semibold))
                    Text(nights == 1 ? "Eine Nacht geladen" : "\(nights) Nächte geladen").font(.subheadline).foregroundStyle(Ink.soft)
                }
            }
            .accessibilityElement(children: .combine)
            if let last {
                HStack(alignment: .top, spacing: 34) {
                    if let v = last.value.sleep { Figures(value: Num.hours(v), label: "Schlaf") }
                    if let v = last.value.restingHR { Figures(value: Num.de(v, 0), label: "Ruhepuls") }
                    if let v = last.value.respiration { Figures(value: Num.de(v, 1), label: "Atemzüge") }
                }
                .padding(.top, 24)
                Text(last.day == store.today ? "Von letzter Nacht" : "Vom \(last.day.dayMonth)").font(.footnote).foregroundStyle(Ink.soft).padding(.top, 8)
            }
            if let at = health.arrived { arrived(at).padding(.top, 24) }
            Button("Nochmal abgleichen") { Task { await health.connect(store) } }.buttonStyle(SolidButton(quiet: true)).padding(.top, 24)
            Text(health.delivers ? "Neue Nächte kommen von selbst, auch wenn Ascend zu ist. Fehlt eine, öffne kurz Google Health." : "Neue Nächte holt sich Ascend beim Öffnen. Fehlt eine, öffne kurz Google Health.")
                .font(.footnote).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
        }
    }

    /// Wann zuletzt etwas Neues kam, und was hilft, wenn es zu lange her ist
    private func arrived(_ at: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Hairline()
            HStack {
                Text("Letzte Werte").font(.body.weight(.semibold))
                Spacer(minLength: 12)
                Text(News.when(at, now: Demo.now)).foregroundStyle(Ink.soft)
            }
            .frame(minHeight: 56)
            .accessibilityElement(children: .combine)
            if Demo.now.timeIntervalSince(at) > 86_400 {
                Text("Seit über einem Tag kam nichts Neues. Öffne einmal Google Health, dann kommen die Werte nach.")
                    .font(.subheadline).fixedSize(horizontal: false, vertical: true).padding(.bottom, 16)
            }
            Hairline()
        }
    }

    // MARK: Von Hand

    private var hand: some View {
        VStack(alignment: .leading, spacing: 16) {
            Hairline()
            Text(health.status == .connected ? "Heute von Hand ändern" : "Oder von Hand für heute").font(.body.weight(.semibold)).padding(.top, 10)
            HStack(alignment: .top) {
                Stepper_(text: Num.hours(sleep), label: "Schlaf", size: 52, minus: { sleep = max(0, sleep - 0.25); typed = false }, plus: { sleep = min(16, sleep + 0.25); typed = false })
                Spacer()
                Stepper_(text: Num.de(pulse, 0), label: "Ruhepuls", size: 52, side: .trailing, minus: { pulse = max(30, pulse - 1); typed = false }, plus: { pulse = min(140, pulse + 1); typed = false })
            }
            Button(typed ? "Eingetragen" : "Eintragen") {
                store.mergeHealth([store.today: HealthDay(sleep: sleep, restingHR: pulse)])
                typed = true
            }
            .buttonStyle(SolidButton(quiet: true)).disabled(typed)
        }
    }
}
