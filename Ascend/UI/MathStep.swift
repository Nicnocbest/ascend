import SwiftUI
import UIKit

/// Rechnen, bis der Wecker Ruhe gibt. Falsch kostet nichts: Dann kommt eine andere Aufgabe, und der Zähler bleibt, wo er ist.
struct MathStep: View {
    var goal: Int
    /// Du bist noch dabei, dann klingelt nichts
    var alive: () -> Void
    /// So viele sind schon richtig
    var count: (Int) -> Void
    @State private var quiz: Quiz
    /// Geht mit jedem falschen Ergebnis um eins hoch, unterwegs wackelt die Zahl
    @State private var shake = 0.0
    @State private var taps = 0
    @Environment(\.accessibilityReduceMotion) private var calm

    init(goal: Int, alive: @escaping () -> Void, count: @escaping (Int) -> Void) {
        self.goal = goal
        self.alive = alive
        self.count = count
        _quiz = State(initialValue: Self.start)
    }

    /// Für die Bilder: -sum 4 würfelt immer dieselben Aufgaben, -solved 2 sind schon richtig, -typed 12 ist schon getippt
    private static var start: Quiz {
        guard let seed = Demo.value("-sum").flatMap(UInt64.init) else { return Quiz() }
        var q = Quiz(seed: seed)
        func type(_ t: String) { t.compactMap(\.wholeNumberValue).forEach { q.press($0) } }
        for _ in 0..<(Demo.value("-solved").flatMap(Int.init) ?? 0) {
            type("\(q.sum.answer)")
            _ = q.enter()
            q.next()
        }
        type(Demo.value("-typed") ?? "")
        return q
    }

    var body: some View {
        GeometryReader { g in
            let room = SumRoom(Double(g.size.height))
            VStack(spacing: 0) {
                Text(left).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    .contentTransition(.numericText(countsDown: true))
                    .animation(calm ? nil : .snappy, value: quiz.solved)
                    .modifier(Readable())
                    .frame(height: room.note)
                    .padding(.top, room.top)
                ZStack { page(room).id(quiz.turn).transition(slide) }
                    .padding(.bottom, room.low)
                Pad(room: room, typed: quiz.typed, press: press, back: back, enter: enter)
            }
            .frame(maxWidth: .infinity)
        }
        .sensoryFeedback(.selection, trigger: taps)
        // Beim letzten Mal meldet sich schon `TaskView`
        .sensoryFeedback(.success, trigger: quiz.solved) { _, n in n < goal }
        .sensoryFeedback(.error, trigger: quiz.missed)
        .onAppear { if quiz.solved > 0 { count(quiz.solved) } }
        .task(id: quiz.missed) { await miss() }
    }

    // MARK: Ablauf

    private func press(_ n: Int) { tap { $0.press(n) } }
    private func back() { tap { $0.back() } }

    private func tap(_ change: (inout Quiz) -> Void) {
        alive()
        taps += 1
        change(&quiz)
        say(typed)
    }

    private func enter() {
        alive()
        guard quiz.enter() == true else { return }
        count(quiz.solved)
        guard quiz.solved < goal else { return say("Richtig.") }
        next()
        say("Richtig. \(left). \(quiz.sum.voice)")
    }

    /// Falsch: Die Zahl wackelt kurz, dann kommt eine andere Aufgabe
    private func miss() async {
        guard quiz.closed, quiz.missed > 0 else { return }
        if !calm { withAnimation(.linear(duration: 0.45)) { shake += 1 } }
        try? await Task.sleep(for: .milliseconds(550))
        guard !Task.isCancelled else { return }
        next()
        say("Stimmt nicht. Neue Aufgabe: \(quiz.sum.voice)")
    }

    private func next() { withAnimation(calm ? .easeInOut(duration: 0.2) : .smooth(duration: 0.4)) { quiz.next() } }

    /// Nur für VoiceOver: was jetzt dasteht, ob es gestimmt hat und gleich die nächste Aufgabe
    private func say(_ text: String) { UIAccessibility.post(notification: .announcement, argument: text) }

    // MARK: Teile

    private var typed: String { quiz.typed.isEmpty ? "leer" : quiz.typed }

    private var left: String {
        let n = goal - quiz.solved
        return n > 1 ? "Noch \(n) Aufgaben" : goal > 1 ? "Letzte Aufgabe" : "Eine Aufgabe"
    }

    /// Die alte geht schnell, die neue kommt weich hinterher. Sonst lägen kurz zwei Aufgaben übereinander.
    private var slide: AnyTransition {
        guard !calm else { return .opacity }
        let come = AnyTransition.offset(x: 90).combined(with: .opacity).animation(.smooth(duration: 0.4).delay(0.1))
        let go = AnyTransition.offset(x: -90).combined(with: .opacity).animation(.easeIn(duration: 0.18))
        return .asymmetric(insertion: come, removal: go)
    }

    /// Aufgabe und Zahl gehören zusammen und gehen auch zusammen
    private func page(_ room: SumRoom) -> some View {
        let lines = quiz.sum.lines
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                ForEach(lines, id: \.self) { Text($0).font(.tall(room.size(lines.count))).lineLimit(1).minimumScaleFactor(0.4) }
            }
            .frame(maxWidth: .infinity, minHeight: room.text, maxHeight: room.text)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(quiz.sum.voice)
            answer(room).padding(.top, room.mid)
        }
        .modifier(Readable())
    }

    private func answer(_ room: SumRoom) -> some View {
        let s = quiz.sum
        return HStack(alignment: .lastTextBaseline, spacing: 12) {
            if !s.lead.isEmpty { Text(s.lead).font(.tall(room.digits)).foregroundStyle(.white.opacity(0.5)).frame(height: room.line) }
            // Der Platz für zwei Ziffern ist immer da, sonst sähe man vorher nicht, wo etwas hinkommt
            Text(quiz.typed.isEmpty ? " " : quiz.typed).font(.tall(room.digits)).contentTransition(.numericText())
                .frame(minWidth: room.digits * 0.86)
                .frame(height: room.line)
                .overlay(alignment: .bottom) { Capsule().fill(.white.opacity(0.4)).frame(height: 2) }
                .modifier(Wobble(turns: shake))
                // Ohne Bewegung wird sie stattdessen blass
                .opacity(calm && quiz.closed && quiz.solved < goal ? 0.4 : 1)
            if !s.unit.isEmpty { Text(s.unit).font(.title3.weight(.semibold)).foregroundStyle(.white.opacity(0.75)) }
        }
        .lineLimit(1)
        .fixedSize()
        .animation(calm ? nil : .snappy(duration: 0.2), value: quiz.typed)
        .frame(height: room.line, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Deine Antwort")
        .accessibilityValue(typed)
    }
}

/// Zehn Ziffern, Löschen und Fertig. Dazwischen gibt es nichts zum Danebentippen: Die Lücke gehört immer zur nächsten Taste.
struct Pad: View {
    var room: SumRoom
    var typed: String
    var press: (Int) -> Void
    var back: () -> Void
    /// nil heißt: Bestätigt wird woanders, und Löschen rückt nach rechts
    var enter: (() -> Void)?

    var body: some View {
        VStack(spacing: 0) {
            ForEach([1, 4, 7], id: \.self) { n in
                HStack(spacing: 0) {
                    digit(n)
                    digit(n + 1)
                    digit(n + 2)
                }
            }
            HStack(spacing: 0) {
                if let enter {
                    delete
                    digit(0)
                    Button(action: enter) { Text("Fertig").font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7) }
                        .buttonStyle(PadKey(room: room, solid: true))
                        .disabled(typed.isEmpty)
                        .accessibilityValue(typed)
                } else {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: room.key).padding(room.gap / 2)
                    digit(0)
                    delete
                }
            }
        }
        .padding(.horizontal, -room.gap / 2)
    }

    private var delete: some View {
        Button(action: back) { Image(systemName: "delete.left").font(.system(size: 25, weight: .medium)) }
            .buttonStyle(PadKey(room: room))
            .buttonRepeatBehavior(.enabled)
            .accessibilityLabel("Löschen")
    }

    private func digit(_ n: Int) -> some View {
        Button { press(n) } label: { Text("\(n)").font(.tall(room.key * 0.54)) }.buttonStyle(PadKey(room: room))
    }
}

/// Eine Taste. Sie leuchtet sofort auf und klingt langsam aus, so sieht man auch mit kleinen Augen, was man getroffen hat.
private struct PadKey: ButtonStyle {
    var room: SumRoom
    /// Weiß für „Fertig“, Glas für den Rest
    var solid = false
    @Environment(\.isEnabled) private var on

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        return configuration.label
            .foregroundStyle(solid ? Color.black : Color.white)
            .frame(maxWidth: .infinity, minHeight: room.key, maxHeight: room.key)
            .background(Color.white.opacity(down && !solid ? 0.26 : 0), in: .capsule)
            .modifier(Pill(solid: solid))
            .opacity(on ? 1 : 0.35)
            .scaleEffect(down ? 0.97 : 1)
            .animation(down ? nil : .easeOut(duration: 0.3), value: down)
            .padding(room.gap / 2)
            .contentShape(.rect)
    }
}

/// Kurzes Kopfschütteln, das ausklingt
private struct Wobble: ViewModifier, Animatable {
    var turns: Double

    var animatableData: Double {
        get { turns }
        set { turns = newValue }
    }

    func body(content: Content) -> some View {
        let t = turns - turns.rounded(.down)
        content.offset(x: 13 * sin(t * 6 * .pi) * (1 - t))
    }
}
