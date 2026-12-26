import Observation
import SwiftUI
import UIKit

/// Die Aufgabe vom Wecker liegt in einem eigenen Fenster über allem, auch über offenen Blättern und der Sperre. Hier ist nichts Privates zu sehen.
@MainActor
@Observable
final class TaskWindow {
    static let shared = TaskWindow()
    /// Ascend ist vorn, und seit wann. In diesem Fenster erfährt SwiftUI das nicht selbst.
    private(set) var front = false
    @ObservationIgnored private(set) var since = Date.distantPast
    @ObservationIgnored private var window: UIWindow?
    @ObservationIgnored private var kind: Wake.Duty.Kind?

    func turn(_ on: Bool) {
        guard on != front else { return }
        front = on
        if on { since = Date() }
    }

    func show(_ duty: Wake.Duty?, _ lock: LockService) {
        guard let duty else {
            guard let w = window else { return }
            (window, kind) = (nil, nil)
            // Das Licht geht in den Morgen über statt einfach weg zu sein
            UIView.animate(withDuration: 0.45, animations: { w.alpha = 0 }, completion: { _ in w.isHidden = true })
            return
        }
        // Aus dem Ausprobieren wird Ernst: dann von vorn
        if kind != duty.kind { window?.isHidden = true; window = nil }
        guard window == nil, let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let host = UIHostingController(rootView: TaskView(duty: duty, lock: lock).preferredColorScheme(.dark).tint(.white))
        host.view.backgroundColor = .black
        let w = UIWindow(windowScene: scene)
        w.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 2)
        w.backgroundColor = .black
        w.overrideUserInterfaceStyle = .dark
        w.accessibilityViewIsModal = true
        w.rootViewController = host
        w.isHidden = false
        (window, kind) = (w, duty.kind)
    }
}

/// Was du machen musst, bis der Wecker Ruhe gibt. Mit jedem Stück steigt das erste Licht.
struct TaskView: View {
    var duty: Wake.Duty
    var lock: LockService
    /// Der wievielte Schritt gerade dran ist
    @State private var at = 0
    /// So weit bist du in diesem Schritt, 0 bis 1
    @State private var part = 0.0
    /// Seitdem klingelt es nicht mehr dauernd, sondern nur, wenn du aufhörst
    @State private var moving = false
    /// Zuletzt etwas gemacht
    @State private var last = Date()
    @State private var held = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var calm
    private let service = AlarmService.shared, cover = TaskWindow.shared

    init(duty: Wake.Duty, lock: LockService) {
        self.duty = duty
        self.lock = lock
        // Für die Bilder: -step 2 ist gleich beim dritten Schritt
        _at = State(initialValue: Demo.value("-step").flatMap(Int.init) ?? 0)
    }

    private var done: Bool { at >= duty.steps.count }
    /// Mit jedem Schritt steigt das Licht. Bei mehreren springt es gleich über den Knopf unten, sonst liefe die Linie mitten durch die Schrift.
    private var rise: Double {
        guard !done else { return 1 }
        let p = (Double(at) + part) / Double(max(1, duty.steps.count))
        return duty.steps.count > 1 && p > 0 ? 0.105 + 0.08 * p : 0.02 + 0.2 * p
    }
    /// So lange darf es still bleiben. Beim Rechnen denkst du auch mal nach.
    private var pause: Double { if !done, case .math = duty.steps[at] { return 40 } else { return 25 } }
    /// Kamera frei und Ascend vorn
    private var live: Bool { cover.front && !lock.asking }

    var body: some View {
        ZStack {
            Horizon(rise: rise)
                .animation(calm ? nil : .easeInOut(duration: done ? 1.8 : 0.9), value: at)
                .animation(calm ? nil : .easeInOut(duration: 0.9), value: part)
                .ignoresSafeArea()
            VStack(spacing: 0) {
                head.padding(.top, 14)
                ZStack {
                    if done { finished.transition(.opacity) } else { step(duty.steps[at]).id(at).transition(.opacity) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                ZStack { foot }.frame(maxWidth: .infinity, minHeight: 84, maxHeight: 84)
            }
            .padding(.horizontal, 24)
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .sensoryFeedback(.success, trigger: at)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { Ringer.shared.stop(); UIApplication.shared.isIdleTimerDisabled = false }
        // Selbst geöffnet, seit es klingelt: Du bist dabei. War Ascend schon offen, klingelt iOS weiter, bis du wirklich anfängst.
        .task(id: cover.front) { if cover.front, cover.since > duty.since { await quiet() } }
        .task(id: cover.front) {
            while !Task.isCancelled {
                // Bis du wirklich dabei bist, klingelt es weiter. Danach wieder, sobald eine Weile nichts passiert.
                let loud = cover.front && duty.kind != .early && !done && (!moving || Date().timeIntervalSince(last) > pause)
                if loud { Ringer.shared.start() } else { Ringer.shared.stop() }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
        // Nach einer Dreiviertelstunde ist der Morgen auch so vorbei
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(20)); service.check() } }
    }

    @ViewBuilder
    private func step(_ s: Wake.Step) -> some View {
        switch s {
        case .light: LightStep(live: live, done: next)
        case .pants: ScanStep(target: .pants, live: live, alive: alive) { _ in next() }
        case let .code(known): ScanStep(target: .code(known), live: live, alive: alive) { code in learn(known, code); next() }
        case let .push(n): PushStep(goal: n, live: live, alive: alive) { grow($0, n) }
        case let .math(n): MathStep(goal: n, alive: alive) { grow($0, n) }
        }
    }

    // MARK: Ablauf

    /// Du bist dabei: Es klingelt nichts dazwischen
    private func alive() {
        last = Date()
        Task { await quiet() }
    }

    private func quiet() async {
        guard Date().timeIntervalSince(held) > 25 else { return }
        held = Date()
        await service.hold()
    }

    /// n von so vielen sind geschafft
    private func grow(_ n: Int, _ goal: Int) {
        if n > 0 { moving = true }
        alive()
        part = Double(n) / Double(max(1, goal))
        if n >= goal { next() }
    }

    private func next() {
        guard !done else { return }
        // Die Lampe geht von allein an, das zählt noch nicht als wach
        if duty.steps[at] != .light { moving = true }
        alive()
        withAnimation(calm ? nil : .easeInOut(duration: 0.35)) { (at, part) = (at + 1, 0) }
        guard done else { return }
        Ringer.shared.stop()
        Task {
            await service.finish()
            try? await Task.sleep(for: .seconds(duty.kind == .drill ? 2.2 : 2.6))
            // Du stehst schon im Bad, also geht es gleich mit der Pflege weiter
            let bath = duty.steps.contains { if case .code = $0 { return true } else { return false } }
            if bath, duty.kind != .drill, AppStore.shared.data.care != nil { CareRouter.shared.open = .morning }
            service.close()
        }
    }

    /// Der erste Strichcode zuhause ist ab jetzt deiner
    private func learn(_ known: String?, _ code: String?) {
        let store = AppStore.shared
        guard known == nil, let code, store.data.place(on: store.today) != .dad else { return }
        store.update { $0.settings.wake?.code = code }
    }

    private func quit() {
        Task {
            await service.finish(skipped: true)
            service.close()
        }
    }

    // MARK: Teile

    private var head: some View {
        VStack(spacing: 8) {
            switch duty.kind {
            case .real: TimelineView(.everyMinute) { t in Text(Bedtime.text(Bedtime.hour(Demo.isOn ? Demo.now : t.date, Day(Demo.isOn ? Demo.now : t.date)))).font(.tall(44)) }
            case .early: Text("Vor dem Wecker").font(.headline)
            case .drill: Text("Zum Ausprobieren").font(.headline)
            }
            if duty.steps.count > 1 {
                HStack(spacing: 5) {
                    ForEach(duty.steps.indices, id: \.self) { i in Capsule().fill(.white.opacity(i < at ? 1 : 0.25)).frame(width: 26, height: 4) }
                }
                .animation(.snappy, value: at)
                .accessibilityElement()
                .accessibilityLabel("Schritt \(min(at + 1, duty.steps.count)) von \(duty.steps.count)")
            }
        }
        .modifier(Readable())
    }

    private var finished: some View {
        VStack(spacing: 6) {
            Text(duty.kind == .drill ? "So geht das" : "Guten Morgen").font(.title.weight(.bold))
            if duty.kind == .drill { Text("Morgens ist der Wecker jetzt still.") }
        }
        .multilineTextAlignment(.center)
        .modifier(Readable())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var foot: some View {
        if !done {
            switch duty.kind {
            case .real: HoldButton(title: "Geht heute nicht", note: "Zehn Sekunden halten", seconds: 10, run: quit)
            case .early: plain("Doch später")
            case .drill: plain("Beenden")
            }
        }
    }

    private func plain(_ name: String) -> some View {
        Button(name, action: quitOrLeave).font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 56).buttonStyle(RowButton()).modifier(Readable())
    }

    /// Freiwillig angefangen und doch nicht: Dann klingelt er wie geplant
    private func quitOrLeave() {
        guard duty.kind == .early else { quit(); return }
        service.close()
    }
}

/// Überschrift und ein Satz darunter, bei jedem Schritt an derselben Stelle
struct StepWords: View {
    var title: String
    var note: String? = nil

    var body: some View {
        VStack(spacing: 6) {
            Text(title).font(.title2.weight(.semibold)).contentTransition(.numericText()).animation(.snappy, value: title)
            if let note { Text(note).font(.body) }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(Readable())
        .accessibilityElement(children: .combine)
        .frame(minHeight: 92, alignment: .top)
    }
}

/// Die Lampe muss leuchten. Meistens ist sie schon an, dann ist dieser Schritt sofort vorbei.
struct LightStep: View {
    var live: Bool
    var done: () -> Void
    @State private var since = Date()
    /// Antwortet sie gar nicht, geht es nach einer Weile auch ohne
    @State private var late = false
    private let lamp = LampService.shared

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Image(systemName: lamp.state == .on ? "lightbulb.max.fill" : "lightbulb").font(.system(size: 120, weight: .thin)).contentTransition(.symbolEffect(.replace))
                .foregroundStyle(lamp.state == .on ? Ink.gain : .white).frame(height: 180).accessibilityHidden(true)
            Spacer(minLength: 0)
            StepWords(title: title, note: note)
            Spacer(minLength: 0)
            if late { HoldButton(title: "Ohne Licht weiter", note: "Drei Sekunden halten", seconds: 3, run: done) }
        }
        .task(id: live) {
            guard live else { return }
            while !Task.isCancelled {
                if await lamp.wake() {
                    try? await Task.sleep(for: .seconds(0.7))
                    if !Task.isCancelled { done() }
                    return
                }
                if Date().timeIntervalSince(since) > 20 { withAnimation { late = true } }
                try? await Task.sleep(for: .seconds(1.2))
            }
        }
    }

    private var title: String {
        switch lamp.state {
        case .on: return "Licht ist an"
        case .silent: return "Mach das Licht an"
        case .locked: return "Die Lampe lässt Ascend nicht ran"
        default: return "Licht geht an"
        }
    }

    private var note: String? {
        switch lamp.state {
        case .silent: return "Deine Lampe antwortet nicht. Ist der Lichtschalter an?"
        case .locked: return "Schalte in der WiZ-App unter Sicherheit „Allow all controls“ ein."
        default: return nil
        }
    }
}

/// Liegestütze. Die Kamera zählt mit.
struct PushStep: View {
    var live: Bool
    var alive: () -> Void
    /// So viele sind es schon
    var count: (Int) -> Void
    @State private var push: PushModel

    init(goal: Int, live: Bool, alive: @escaping () -> Void, count: @escaping (Int) -> Void) {
        self.live = live
        self.alive = alive
        self.count = count
        _push = State(initialValue: PushModel(goal: goal))
    }

    var body: some View {
        GeometryReader { g in
            let ring = min(g.size.width - 24, g.size.height * 0.58)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ZStack {
                    Beads(goal: push.goal, count: push.count)
                    middle(ring)
                }
                .frame(width: ring, height: ring)
                Spacer(minLength: 0)
                StepWords(title: title, note: note)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity)
        }
        .contentShape(.rect)
        .onTapGesture { push.tap() }
        .sensoryFeedback(.impact(weight: .heavy), trigger: push.count)
        .onDisappear { push.end() }
        // Face ID und das Zählen brauchen dieselbe Kamera, deshalb nacheinander
        .task(id: live) { if live { push.begin() } else { push.end() } }
        .onChange(of: push.step) { _, s in if s == .top || s == .bottom { alive() } }
        // Für das Bild bleibt es stehen
        .onChange(of: push.count) { _, n in if !Demo.isOn || Demo.value("-pushes") == "go" { count(n) } }
    }

    @ViewBuilder
    private func middle(_ ring: CGFloat) -> some View {
        if push.count == 0, [.wait, .lay, .come].contains(push.step) {
            FigureView(id: "pushUp", moving: true)
                .frame(width: ring * 0.66, height: ring * 0.66)
                .overlay(alignment: .topLeading) {
                    // Hier liegt das iPhone
                    let u = ring * 0.66 / 120
                    Capsule().fill(Ink.gain).frame(width: 15 * u, height: 2.6 * u).offset(x: 7 * u, y: 109.6 * u)
                }
                .offset(y: -ring * 0.13)
                .transition(.opacity)
        } else {
            // Wird größer, je tiefer du bist. So siehst du, dass es dich sieht.
            Circle().stroke(.white.opacity(push.done ? 0 : 0.4), lineWidth: 1.5).scaleEffect(0.5 + 0.38 * push.dip).animation(.linear(duration: 0.08), value: push.dip)
            Text("\(push.count)").font(.tall(ring * 0.62)).lineLimit(1).minimumScaleFactor(0.5).contentTransition(.numericText())
                .animation(.snappy(duration: 0.25), value: push.count)
                .modifier(Readable())
                .accessibilityLabel("\(push.count) von \(push.goal) Liegestützen")
        }
    }

    private var title: String {
        switch push.step {
        case .wait: return "\(push.goal) Liegestütze"
        case .lay: return "Leg das iPhone auf den Boden"
        case .come: return "Geh in den Stütz"
        case .top, .bottom: return push.count == 0 ? (push.step == .top ? "Runter" : "Und hoch") : "Noch \(push.goal - push.count)"
        case .touch: return push.count == 0 ? "Mit der Nase aufs Display" : "Noch \(push.goal - push.count)"
        }
    }

    private var note: String? {
        switch push.step {
        case .lay: return "Display nach oben, unter dein Gesicht."
        case .come: return "Gesicht über dem iPhone.\nAuf den Knien zählt auch."
        case .touch: return push.count == 0 ? "Die Kamera geht gerade nicht. Tipp bei jedem Liegestütz einmal drauf." : nil
        default: return nil
        }
    }
}

/// So viele Perlen, wie du Liegestütze brauchst. Jeder füllt eine.
private struct Beads: View {
    var goal: Int
    var count: Int

    var body: some View {
        let part = 1 / Double(max(1, goal)), gap = min(0.022, part * 0.34)
        ZStack {
            ForEach(0..<goal, id: \.self) { i in
                Circle().trim(from: Double(i) * part + gap, to: Double(i + 1) * part - gap)
                    .stroke(i < count ? Ink.gain : Color.white.opacity(0.2), style: StrokeStyle(lineWidth: 11, lineCap: .round))
            }
        }
        .rotationEffect(.degrees(-90))
        .padding(6)
        .animation(.spring(duration: 0.4, bounce: 0.4), value: count)
        .accessibilityHidden(true)
    }
}

/// Knopf, der erst nach langem Halten auslöst. Loslassen fängt von vorn an.
struct HoldButton: View {
    var title: String
    var note: String
    var seconds: Double
    var run: () -> Void
    @State private var down = false

    var body: some View {
        VStack(spacing: 2) {
            Text(title).font(.body.weight(.semibold))
            Text(note).font(.footnote).foregroundStyle(.white.opacity(0.75))
        }
        .modifier(Readable())
        .frame(maxWidth: .infinity, minHeight: 60)
        .overlay(alignment: .bottom) {
            Capsule().fill(.white).frame(height: 3).scaleEffect(x: down ? 1 : 0, anchor: .leading).opacity(down ? 1 : 0)
                .animation(down ? .linear(duration: seconds) : .easeOut(duration: 0.2), value: down)
        }
        .contentShape(.rect)
        .onLongPressGesture(minimumDuration: seconds, maximumDistance: 80, perform: run) { down = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { run() }
    }
}
