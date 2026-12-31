import SwiftUI

struct OnboardingView: View {
    @Environment(AppStore.self) private var store
    @State private var page = Int(Demo.value("-page") ?? "0") ?? 0
    @State private var photo: Angle?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if page == 0 { Rising().ignoresSafeArea().transition(.opacity) }
            VStack(alignment: .leading, spacing: 0) {
                if page > 0 { steps }
                Group {
                    switch page {
                    case 0: hello
                    case 1: photos
                    case 2: week
                    case 3: weights
                    case 4: fitbit
                    default: last
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .mask { edge }
                .transition(.opacity)
                Button(page == 0 ? "Los geht's" : page == 5 ? "Fertig" : "Weiter") {
                    if page == 5 { WhatsNew.skip(); store.update { $0.settings.onboarded = true; $0.startDay = store.today; $0.dadWeek = store.today.weekStart } } else { withAnimation(.snappy) { page += 1 } }
                }
                .buttonStyle(SolidButton())
                if page > 0 {
                    Button("Zurück") { withAnimation(.snappy) { page -= 1 } }.font(.subheadline).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(RowButton())
                }
            }
            .padding(24)
        }
        .sheet(item: $photo) { ImportView(angle: $0) }
    }

    /// Wie weit du bist, wie oben im Training
    private var steps: some View {
        HStack(spacing: 5) {
            ForEach(1..<6, id: \.self) { i in Capsule().fill(Color.white.opacity(i <= page ? 1 : 0.22)).frame(height: 4) }
        }
        .animation(.snappy, value: page)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Schritt \(page) von 5")
    }

    /// Blendet scrollende Seiten unten aus. Seitlich breiter, sonst schneidet sie die Schalter an.
    private var edge: some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: (2...4).contains(page) ? 34 : 0)
        }
        .padding(.horizontal, -24)
    }

    private func head(_ t: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t).font(.largeTitle.weight(.bold)).accessibilityAddTraits(.isHeader)
            Text(s).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 28)
    }

    private var hello: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            Text("Ascend").font(.tall(124)).padding(.leading, -4)
            Text("Noch \(max(0, store.data.goalDay - store.today)) Tage bis zum \(store.data.goalDay.full). Jeder Haken bringt dich höher.").font(.title3).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 34)
        }
    }

    private var photos: some View {
        VStack(alignment: .leading, spacing: 24) {
            head("Dein Foto von 2025", "Damit vergleicht die App dein Gesicht. Am besten gerade in die Kamera und gut beleuchtet.")
            // Vorne ist wichtig, die Seiten sind nur ein Zusatz
            GeometryReader { g in
                let gap = 12.0, wide = (Double(g.size.width) - gap) * 0.68, high = wide * 680 / 512
                HStack(alignment: .top, spacing: gap) {
                    tile(.front).frame(width: wide, height: high)
                    VStack(spacing: gap) {
                        tile(.left)
                        tile(.right)
                    }
                    .frame(height: high)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func tile(_ a: Angle) -> some View {
        let old = store.data.faces(a).first { !$0.guided }
        let image = old.flatMap { PhotoVault.image($0.file) }
        return Button { photo = a } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Ink.fill)
                if let image {
                    Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill() }.clipped()
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "plus").font(.system(size: a == .front ? 28 : 20, weight: .semibold))
                        Text(a.label).font(.subheadline.weight(.semibold))
                        if a != .front { Text("wenn du hast").font(.caption).foregroundStyle(Ink.soft) }
                    }
                }
            }
            .clipShape(.rect(cornerRadius: 26, style: .continuous))
            .contentShape(.rect(cornerRadius: 26))
        }
        .buttonStyle(RowButton())
        .accessibilityLabel(a.label)
        .accessibilityValue(image == nil ? "Noch kein Foto" : "Foto gewählt")
    }

    private var week: some View {
        VStack(alignment: .leading, spacing: 24) {
            head("Deine Woche", "Brust und Rücken wechseln sich ab, Arme und Bauch sind immer dabei.")
            ScrollView { WeekEditor().padding(.bottom, 24) }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
        }
    }

    private var weights: some View {
        VStack(alignment: .leading, spacing: 18) {
            head("Deine Gewichte", "Schau kurz ins alte Widget und stell hier das Gleiche ein.")
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(["bench", "row", "curl", "pushUpFeet", "dips", "pullUp"], id: \.self) { id in
                        let e = Library.get(id), s = store.data.state(id)
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(e.name).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
                                Text(e.kind == .weight ? "kg \(e.note)" : "Wiederholungen").font(.subheadline).foregroundStyle(Ink.soft)
                            }
                            Spacer(minLength: 8)
                            key("minus") { set(e, -1) }
                            Text(e.kind == .weight ? Num.de(s.load) : "\(s.target)").font(.tall(32)).frame(width: 62)
                            key("plus") { set(e, 1) }
                        }
                        .frame(minHeight: 70)
                        Hairline()
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func key(_ icon: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: icon).font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44).background(Ink.fill, in: .circle) }
            .buttonStyle(RowButton()).buttonRepeatBehavior(.enabled).accessibilityLabel(icon == "plus" ? "Mehr" : "Weniger")
    }

    private func set(_ e: Exercise, _ dir: Double) {
        store.update { d in
            var s = d.state(e.id)
            if e.kind == .weight { s.load = max(0, s.load + dir * e.step) } else { s.target = max(1, s.target + Int(dir)) }
            d.states[e.id] = s
        }
    }

    private var fitbit: some View {
        VStack(alignment: .leading, spacing: 18) {
            head("Fitbit verbinden", "Nach guten Nächten wird dein Training härter, nach schlechten lockerer.")
            FitbitView(embedded: true)
        }
    }

    private var last: some View {
        VStack(alignment: .leading, spacing: 26) {
            head("Fast fertig", "Alles bleibt auf deinem iPhone.")
            VStack(spacing: 0) {
                toggle("Mit Face ID sperren", "Nur du siehst deine Fotos", \.settings.faceLock)
                Hairline()
                toggle("Morgens um 7 erinnern", "Foto, Kreatin und Tagesform", \.settings.morningReminder)
                Hairline()
                toggle("Sonntags erinnern", "Statistik und Seitenprofile", \.settings.sundayReminder)
            }
        }
    }

    private func toggle(_ t: String, _ s: String, _ k: WritableKeyPath<AppData, Bool>) -> some View {
        Toggle(isOn: Binding(get: { store.data[keyPath: k] }, set: { v in
            store.update { $0[keyPath: k] = v }
            if k != \AppData.settings.faceLock {
                Task { if await Notifier.allow() { Notifier.schedule(store.data.settings) } else { store.update { $0[keyPath: k] = false } } }
            }
        })) {
            VStack(alignment: .leading, spacing: 1) {
                Text(t).font(.body.weight(.semibold))
                Text(s).font(.subheadline).foregroundStyle(Ink.soft)
            }
        }
        .tint(Ink.gain)
        .frame(minHeight: 72)
    }
}

/// Der ganze Weg bis nach oben als Begrüßung
private struct Rising: View {
    @State private var on = 0.0
    @Environment(\.accessibilityReduceMotion) private var calm

    /// So könnte es aussehen, wenn du oben ankommst
    private let way: Ascent.Shape = {
        var line: [(x: Double, y: Double)] = [(0, 0)]
        var y = 0.0
        for i in 1...120 {
            y += (i * 7) % 11 < 8 ? 0.0083 : 0.0032
            line.append((x: Double(i) / 150, y: min(0.86, y)))
        }
        return Ascent.Shape(done: line, todayX: 0.8, share: 1, ticks: 300)
    }()

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                DawnView(shape: way, stars: Array(20_800..<20_860), top: 170, reveal: on).frame(height: max(300, g.size.height * 0.62))
                Spacer(minLength: 0)
            }
        }
        .onAppear { if calm { on = 1 } else { withAnimation(.easeInOut(duration: 2.4)) { on = 1 } } }
        .accessibilityHidden(true)
    }
}
