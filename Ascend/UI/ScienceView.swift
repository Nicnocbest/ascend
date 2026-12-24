import SwiftUI

/// Ein Thema mit seinen Studien
struct ScienceGroup: Identifiable {
    var id: String
    var title: String
    var list: [Finding]

    static let training = ScienceGroup(id: "training", title: "Training", list: Science.training)
    static let food = ScienceGroup(id: "food", title: "Essen und Schlaf", list: Science.food)
    static let skin = ScienceGroup(id: "skin", title: "Haut", list: Science.skin)
    static let health = ScienceGroup(id: "health", title: "Krank werden", list: Science.health)
    static let all = [training, food, skin, health, posture]
}

/// Worauf der Plan, die Vorschläge und die Pflege aufbauen. Antippen zeigt, was herauskam und was Ascend daraus macht.
struct ScienceView: View {
    var groups = ScienceGroup.all
    @State private var open: String? = Demo.value("-finding")

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Fast alles davon wurde mit Erwachsenen untersucht. Studien mit Jugendlichen gibt es nur wenige.")
                    .foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                ForEach(groups) { g in
                    Section_(title: g.title).padding(.top, 30).padding(.bottom, 6)
                    ForEach(g.list) { f in
                        Hairline()
                        row(f)
                    }
                    Hairline()
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .background(.black)
        .navigationTitle("Was die Studien sagen")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: open)
    }

    @ViewBuilder private func row(_ f: Finding) -> some View {
        let on = open == f.id
        Button { withAnimation(.snappy) { open = on ? nil : f.id } } label: {
            HStack {
                Text(f.topic).font(.body.weight(.semibold)).multilineTextAlignment(.leading)
                Spacer(minLength: 12)
                Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint).rotationEffect(.degrees(on ? 180 : 0))
            }
            .frame(minHeight: 58)
        }
        .buttonStyle(RowButton())
        .accessibilityValue(on ? "Offen" : "Zu")
        if on {
            VStack(alignment: .leading, spacing: 14) {
                Text(f.claim).foregroundStyle(.white.opacity(0.78))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Was Ascend daraus macht").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.gain)
                    Text(f.meaning)
                }
                if let u = URL(string: f.url) {
                    Link(destination: u) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(f.source).multilineTextAlignment(.leading)
                            Image(systemName: "arrow.up.right").font(.system(size: 11, weight: .bold))
                        }
                        .font(.footnote).foregroundStyle(Ink.soft).frame(minHeight: 36, alignment: .leading)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 16)
            .transition(.opacity)
        }
    }
}
