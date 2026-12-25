import AudioToolbox
import SwiftUI

/// Vor dem ersten Satz: ein Bildschirm pro Bewegung, wechselt von allein. Antippen hält an.
struct WarmupView: View {
    var steps: [Warmup.Step]
    var title: String
    /// Knopf, um alles zu überspringen. nil: gibt es nicht
    var skip: String?
    /// Du gehst ganz raus aus dem Training
    var close: () -> Void
    /// Ab in den ersten Satz. false = zu früh übersprungen
    var done: (Bool) -> Void

    @State private var index: Int
    @State private var clock: Countdown
    @State private var beat = 0
    @Environment(\.scenePhase) private var scene

    init(steps: [Warmup.Step], title: String = "Aufwärmen", skip: String? = "Ohne Aufwärmen", close: @escaping () -> Void, done: @escaping (Bool) -> Void) {
        self.steps = steps
        self.title = title
        self.skip = skip
        self.close = close
        self.done = done
        // Für die Bilder lässt sich mitten hinein starten
        let i = min(max(0, Demo.value("-warm").flatMap(Int.init) ?? 0), steps.count - 1)
        var c = Countdown(Double(steps[i].seconds))
        if Demo.isOn, i > 0 { c = Countdown(c.total, now: Date().addingTimeInterval(-c.total / 3)) }
        _index = State(initialValue: i)
        _clock = State(initialValue: c)
    }

    private var step: Warmup.Step { steps[index] }
    private var timed: Bool { step.seconds > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            TimelineView(.animation(minimumInterval: 1 / 60, paused: !timed || clock.paused)) { t in
                // Nach dem Anhalten kann die Uhr der Zeitleiste kurz nachhängen
                let now = max(t.date, Date())
                page(now)
                    .onChange(of: timed && clock.left(now) <= 0) { _, over in
                        if over { AudioServicesPlaySystemSound(1013); forward() }
                    }
                    .sensoryFeedback(.impact(weight: .light), trigger: Int(clock.left(now).rounded(.up))) { _, n in timed && (1...3).contains(n) }
            }
            Button("Weiter") { forward() }.buttonStyle(SolidButton())
            if let skip {
                Button(index == 0 ? skip : "Überspringen") { done(2 * index >= steps.count) }
                    .font(.subheadline).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(RowButton()).padding(.vertical, 4)
            } else {
                Color.clear.frame(height: 16)
            }
        }
        .padding(.horizontal, 24)
        .sensoryFeedback(.success, trigger: beat)
        .onAppear { CoachService.shared.step(step) }
        .onChange(of: index) { CoachService.shared.step(step) }
        // Wer weggeht, soll nicht alles verpassen
        .onChange(of: scene) { _, s in if s == .background { clock.pause() } }
    }

    private func forward() {
        beat += 1
        guard index + 1 < steps.count else { done(true); return }
        withAnimation(.easeInOut(duration: 0.3)) {
            index += 1
            clock = Countdown(Double(steps[index].seconds))
        }
    }

    private func toggle() {
        guard timed else { return }
        if clock.paused { clock.resume() } else { clock.pause() }
    }

    private var top: some View {
        HStack(spacing: 14) {
            Button(action: close) { GlassIcon(name: "xmark", size: 15) }.accessibilityLabel("Beenden")
            HStack(spacing: 5) {
                ForEach(steps.indices, id: \.self) { i in bar(i) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(title), \(index + 1) von \(steps.count)")
            CoachButton()
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
    }

    private func bar(_ i: Int) -> some View {
        Capsule().fill(Color.white.opacity(i < index ? 1 : i == index ? 0.55 : 0.24)).frame(height: 4)
    }

    private func page(_ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(timed ? title : "Zum Reinkommen").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.soft).padding(.top, 18)
            FigureView(id: step.figure, moving: true, cropped: true, stage: true, clock: timed ? clock.passed(now) : nil)
                .frame(maxWidth: .infinity, minHeight: 120, maxHeight: .infinity)
                .padding(.vertical, 16)
                .id(step.id)
                .transition(.opacity)
            Text(step.name).font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Text(step.text).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            if timed { time(now) } else { load }
        }
        .contentShape(.rect)
        .onTapGesture { toggle() }
        .accessibilityAction(named: clock.paused ? "Weiterlaufen lassen" : "Anhalten") { toggle() }
    }

    private func time(_ now: Date) -> some View {
        let left = Int(clock.left(now).rounded(.up))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(left)").font(.tall(104)).contentTransition(.numericText(countsDown: true))
                    .accessibilityLabel("Noch \(left) Sekunden")
                if clock.paused { Text("Angehalten, tipp zum Weitermachen").font(.subheadline.weight(.semibold)) }
            }
            .frame(height: 100)
            GeometryReader { g in
                Capsule().fill(Color.white.opacity(0.24))
                Capsule().fill(.white).frame(width: g.size.width * clock.left(now) / max(1, clock.total))
            }
            .frame(height: 4)
            .accessibilityHidden(true)
        }
        .padding(.top, 10)
        .padding(.bottom, 24)
    }

    private var load: some View {
        HStack(alignment: .lastTextBaseline, spacing: 14) {
            Text("\(step.reps)").font(.tall(104))
            VStack(alignment: .leading, spacing: 1) {
                Text("Mal").foregroundStyle(Ink.soft)
                Text(step.load).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(height: 100)
        .accessibilityElement(children: .combine)
        .padding(.top, 10)
        .padding(.bottom, 38)
    }
}
