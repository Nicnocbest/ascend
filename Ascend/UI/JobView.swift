import SwiftUI

/// Was du morgens machen musst, bis der Wecker Ruhe gibt
struct JobView: View {
    @Environment(AppStore.self) private var store
    private let service = AlarmService.shared
    private var wake: Wake { store.data.settings.wake ?? Wake(work: false) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Schlummern gibt es nicht. Machst du ihn aus, klingelt er nach \(Int(Wake.again)) Sekunden wieder, bis du das hier geschafft hast.")
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 6).padding(.bottom, 20)
                Hairline()
                ForEach(Wake.Job.allCases) { j in
                    pick(j.title, j.text, j)
                    if wake.job == j { more(j).transition(.opacity) }
                    Hairline()
                }
                pick("Keine", store.data.settings.lamps?.isEmpty == false ? "Er ist still, sobald deine Lampe leuchtet" : "Ausmachen reicht", nil)
                Hairline()
                if wake.job != nil {
                    Button("Jetzt ausprobieren") { service.start(Wake.Duty(steps: Wake.steps(store.data, on: store.today), since: Date(), kind: .drill)) }.buttonStyle(SolidButton(quiet: true)).padding(.top, 26)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .modifier(DemoScroll())
        .background(.black)
        .navigationTitle("Aufgabe")
        .navigationBarTitleDisplayMode(.inline)
        .animation(.snappy, value: store.data.settings.wake)
        .sensoryFeedback(.selection, trigger: wake.job)
    }

    private func pick(_ title: String, _ note: String, _ j: Wake.Job?) -> some View {
        let on = wake.job == j
        return Button { set { $0.job = j; $0.goal = nil } } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold))
                    Text(note).font(.subheadline).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Tick(done: on)
            }
            .frame(minHeight: 76)
        }
        .buttonStyle(RowButton())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private func more(_ j: Wake.Job) -> some View {
        if j == .bed { ScanSetup().padding(.top, 6).padding(.bottom, 18) }
        if !j.goals.isEmpty {
            Segments(options: j.goals, selected: wake.goal ?? j.goals[1], name: { "\($0)" }) { n in set { $0.goal = n } }.padding(.bottom, 18)
        }
    }

    private func set(_ change: (inout Wake) -> Void) {
        store.update { d in
            var w = d.settings.wake ?? Wake(work: false)
            change(&w)
            d.settings.wake = w
        }
    }
}
