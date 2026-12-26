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

/// Liegestütze, bis der Wecker Ruhe gibt. Mit jedem steigt das erste Licht ein Stück.
struct TaskView: View {
    var duty: Wake.Duty
    var lock: LockService
    @State private var push: PushModel
    @State private var held = Date.distantPast
    @Environment(\.accessibilityReduceMotion) private var calm
    private let service = AlarmService.shared, cover = TaskWindow.shared

    init(duty: Wake.Duty, lock: LockService) {
        self.duty = duty
        self.lock = lock
        _push = State(initialValue: PushModel(goal: duty.goal))
    }

    var body: some View {
        GeometryReader { g in
            let ring = min(g.size.width - 72, g.size.height * 0.42)
            ZStack {
                Horizon(rise: push.done ? 1 : 0.02 + 0.2 * Double(push.count) / Double(max(1, push.goal)))
                    .animation(calm ? nil : .easeInOut(duration: push.done ? 1.8 : 0.9), value: push.count)
                    .ignoresSafeArea()
                VStack(spacing: 0) {
                    head.padding(.top, 14)
                    Spacer(minLength: 0)
                    ZStack {
                        Beads(goal: push.goal, count: push.count)
                        middle(ring)
                    }
                    .frame(width: ring, height: ring)
                    Spacer(minLength: 0)
                    words.frame(minHeight: 92, alignment: .top)
                    Spacer(minLength: 0)
                    ZStack { foot }.frame(maxWidth: .infinity, minHeight: 84, maxHeight: 84)
                }
                .padding(.horizontal, 24)
                .frame(width: g.size.width)
            }
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .contentShape(.rect)
        .onTapGesture { push.tap() }
        .sensoryFeedback(.impact(weight: .heavy), trigger: push.count)
        .sensoryFeedback(.success, trigger: push.done) { _, now in now }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { push.end(); UIApplication.shared.isIdleTimerDisabled = false }
        // Face ID und das Zählen brauchen dieselbe Kamera, deshalb nacheinander
        .task(id: cover.front && !lock.asking) {
            guard cover.front, !lock.asking else { push.end(); return }
            push.begin()
            // Selbst geöffnet, seit es klingelt: Du bist dabei. War Ascend schon offen, klingelt es weiter, bis du wirklich anfängst.
            if cover.since > duty.since { await quiet() }
        }
        .onChange(of: push.step) { _, s in if s == .top || s == .bottom { Task { await quiet() } } }
        .onChange(of: push.count) { Task { await counted() } }
        // Nach einer Dreiviertelstunde ist der Morgen auch so vorbei
        .task { while !Task.isCancelled { try? await Task.sleep(for: .seconds(20)); service.check() } }
    }

    /// Solange du dabei bist, klingelt nichts dazwischen
    private func quiet() async {
        guard Date().timeIntervalSince(held) > 60 else { return }
        held = Date()
        await service.hold()
    }

    private func counted() async {
        guard push.done else { await quiet(); return }
        // Für das Bild bleibt es stehen
        if Demo.isOn, Demo.value("-pushes") != "go" { return }
        await service.finish()
        try? await Task.sleep(for: .seconds(duty.kind == .drill ? 2.2 : 3))
        service.close()
    }

    private func quit() {
        push.end()
        Task {
            await service.finish(skipped: true)
            service.close()
        }
    }

    // MARK: Teile

    private var head: some View {
        VStack(spacing: 2) {
            switch duty.kind {
            case .real: TimelineView(.everyMinute) { t in Text(Bedtime.text(Bedtime.hour(Demo.isOn ? Demo.now : t.date, Day(Demo.isOn ? Demo.now : t.date)))).font(.tall(44)) }
            case .early: Text("Vor dem Wecker").font(.headline)
            case .drill: Text("Zum Ausprobieren").font(.headline)
            }
        }
        .modifier(Readable())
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

    private var words: some View {
        VStack(spacing: 6) {
            Text(title).font(.title2.weight(.semibold)).contentTransition(.numericText()).animation(.snappy, value: push.count)
            if let note { Text(note).font(.body) }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .modifier(Readable())
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        if push.done { return duty.kind == .drill ? "So geht das" : "Guten Morgen" }
        switch push.step {
        case .wait: return "\(push.goal) Liegestütze"
        case .lay: return "Leg das iPhone auf den Boden"
        case .come: return "Geh in den Stütz"
        case .top, .bottom: return push.count == 0 ? (push.step == .top ? "Runter" : "Und hoch") : "Noch \(push.goal - push.count)"
        case .touch: return push.count == 0 ? "Mit der Nase aufs Display" : "Noch \(push.goal - push.count)"
        }
    }

    private var note: String? {
        if push.done { return duty.kind == .drill ? "Morgens ist der Wecker jetzt still." : nil }
        switch push.step {
        case .lay: return "Display nach oben, unter dein Gesicht."
        case .come: return "Gesicht über dem iPhone.\nAuf den Knien zählt auch."
        case .touch: return push.count == 0 ? "Die Kamera geht gerade nicht. Tipp bei jedem Liegestütz einmal drauf." : nil
        default: return nil
        }
    }

    @ViewBuilder
    private var foot: some View {
        if !push.done {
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
        push.end()
        service.close()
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
