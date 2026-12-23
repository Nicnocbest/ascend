import SwiftUI

struct OnboardingView: View {
    @Environment(AppStore.self) private var store
    @State private var page = Int(Demo.value("-page") ?? "0") ?? 0
    @State private var photo: Angle?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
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
                .mask { VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: page == 3 || page == 4 ? 34 : 0) } }
                .transition(.opacity)
                Button(page == 0 ? "Los geht's" : page == 5 ? "Fertig" : "Weiter") {
                    if page == 5 { store.update { $0.settings.onboarded = true; $0.startDay = store.today } } else { withAnimation(.snappy) { page += 1 } }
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

    private func head(_ t: String, _ s: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t).font(.largeTitle.weight(.bold))
            Text(s).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 20)
    }

    private var hello: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()
            Rising().frame(height: 260)
            Text("Ascend").font(.tall(120)).padding(.leading, -4).padding(.top, 10)
            Text("Noch \(max(0, store.data.goalDay - store.today)) Tage bis zum \(store.data.goalDay.full). Jeder Haken hebt die Linie.").font(.title3).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
    }

    private var photos: some View {
        VStack(alignment: .leading, spacing: 24) {
            head("Dein Foto von 2025", "Damit vergleicht die App dein Gesicht. Am besten gerade in die Kamera und gut beleuchtet. Die Seiten kannst du auch weglassen.")
            HStack(spacing: 12) {
                ForEach(Angle.allCases) { a in
                    Button { photo = a } label: {
                        VStack(spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 18).fill(Ink.fill)
                                if let f = store.data.faces(a).first(where: { !$0.guided }), let i = PhotoVault.image(f.file) {
                                    Image(uiImage: i).resizable().scaledToFill()
                                } else {
                                    Image(systemName: "plus").font(.system(size: 22, weight: .semibold))
                                }
                            }
                            .aspectRatio(512 / 680, contentMode: .fit)
                            .clipShape(.rect(cornerRadius: 18))
                            Text(a.label).font(.subheadline.weight(.semibold))
                        }
                    }
                    .buttonStyle(RowButton())
                }
            }
        }
    }

    private var week: some View {
        VStack(alignment: .leading, spacing: 30) {
            head("Deine Woche", "Brust und Rücken kommen je zweimal dran, Arme und Bauch sind immer dabei.")
            days("Wann ist Fußball?", { store.data.week[$0] == .football }) { i in
                store.update { d in d.week[i] = d.week[i] == .football ? .rest : .football; d.week = Self.fill(d.week) }
            }
            days("Wann bist du bei Papa?", { store.data.dadDays[$0] }) { i in store.update { $0.dadDays[i].toggle() } }
            VStack(alignment: .leading, spacing: 10) {
                Text("So sieht sie aus").font(.body.weight(.semibold))
                HStack(spacing: 0) {
                    ForEach(Planner.days(store.data, from: store.today.weekStart + 7, count: 7, today: store.today.weekStart + 7)) { d in
                        VStack(spacing: 4) {
                            Text(d.day.shortName).font(.footnote).foregroundStyle(Ink.soft)
                            Text(d.focus?.short ?? d.kind.label).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(d.focus == nil ? Ink.soft : .white)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    /// Verteilt vier Trainings auf die freien Tage, mit möglichst viel Abstand
    static func fill(_ w: [DayKind]) -> [DayKind] {
        let free = w.indices.filter { w[$0] != .football }
        var out = w
        for i in free { out[i] = .rest }
        let best = free.count <= 4 ? free : pick(free)
        for i in best { out[i] = .training }
        return out
    }

    private static func pick(_ free: [Int]) -> [Int] {
        var best: [Int] = [], score = -1.0
        for m in 0..<(1 << free.count) where m.nonzeroBitCount == 4 {
            let c = free.indices.filter { m & (1 << $0) != 0 }.map { free[$0] }
            // Nie drei Tage am Stück, Sonntag lieber frei
            var run = 1, longest = 1
            for k in 1..<4 { run = c[k] == c[k - 1] + 1 ? run + 1 : 1; longest = max(longest, run) }
            let pairs = Double((c[2] - c[0]) + (c[3] - c[1]))
            let s = pairs - (longest > 2 ? 10 : 0) - (c.contains(6) ? 1.5 : 0)
            if s > score { score = s; best = c }
        }
        return best
    }

    private func days(_ t: String, _ on: @escaping (Int) -> Bool, _ tap: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t).font(.body.weight(.semibold))
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { i in
                    Button { tap(i) } label: {
                        Text(Day.shortNames[i]).font(.subheadline.weight(.semibold)).foregroundStyle(on(i) ? .black : .white)
                            .frame(maxWidth: .infinity, minHeight: 46).background(on(i) ? Color.white : Ink.fill, in: .rect(cornerRadius: 14))
                    }
                    .buttonStyle(RowButton())
                    .accessibilityLabel(Day.longNames[i]).accessibilityAddTraits(on(i) ? .isSelected : [])
                }
            }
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
            head("Fitbit verbinden", "Dann sieht die App deinen Schlaf und Ruhepuls und merkt, wenn etwas nicht stimmt.")
            FitbitView(embedded: true)
        }
    }

    private var last: some View {
        VStack(alignment: .leading, spacing: 26) {
            head("Fast fertig", "Alles bleibt auf deinem iPhone.")
            VStack(spacing: 0) {
                toggle("Mit Face ID sperren", "Nur du siehst deine Fotos", \.settings.faceLock)
                Hairline()
                toggle("Morgens um 7 erinnern", "Foto und Kreatin", \.settings.morningReminder)
                Hairline()
                toggle("Sonntags erinnern", "Report und Seitenprofile", \.settings.sundayReminder)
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

/// Die steigende Linie als Begrüßung
private struct Rising: View {
    @State private var on = false
    var body: some View {
        GeometryReader { g in
            let p = Path { p in
                let w = g.size.width, h = g.size.height
                p.move(to: CGPoint(x: 0, y: h - 4))
                p.addCurve(to: CGPoint(x: w - 6, y: 8), control1: CGPoint(x: w * 0.5, y: h - 4), control2: CGPoint(x: w * 0.55, y: h * 0.2))
            }
            p.stroke(Color.white.opacity(0.2), lineWidth: 1.5)
            p.trimmedPath(from: 0, to: on ? 1 : 0).stroke(.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            Circle().fill(Ink.gain).frame(width: 14, height: 14).position(x: g.size.width - 6, y: 8).opacity(on ? 1 : 0)
        }
        .onAppear { withAnimation(.easeInOut(duration: 1.4)) { on = true } }
        .accessibilityHidden(true)
    }
}
