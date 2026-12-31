import PhotosUI
import SwiftUI
import UIKit

/// Der Food-Tab: scannen oder schreiben, dann siehst du das Eiweiß und was es dir bringt
struct EatView: View {
    @Environment(AppStore.self) private var store
    @State private var camera = false
    @State private var picked: PhotosPickerItem?
    @State private var text = ""
    @State private var draft: Draft?
    @State private var busy = false
    @State private var trouble: String?
    @State private var ideas = false
    @FocusState private var typing: Bool

    /// Was gleich eingetragen wird
    struct Draft: Identifiable {
        var id = UUID()
        var bites: [Bite] = []
        var creatine = false
        var choices: [Known] = []
        var print: [Float]? = nil
        /// Sieht aus wie dein Becher, du musst nur noch Ja sagen
        var ask = false
        var note: String? = nil
    }

    private var today: [Eaten] { (store.data.eaten ?? []).filter { $0.day == store.today } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ScreenTitle("Food")
                sum.padding(.top, 14)
                enter.padding(.top, 24)
                if let trouble { Text(trouble).font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 12).fixedSize(horizontal: false, vertical: true) }
                list.padding(.top, 34)
                Button { ideas = true } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Was soll ich essen?").font(.body.weight(.semibold))
                            Text("Ideen für heute, mit Einkaufszettel").font(.subheadline).foregroundStyle(Ink.soft)
                        }
                        Spacer(minLength: 12)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Ink.faint)
                    }
                    .frame(minHeight: 72)
                    .overlay(alignment: .top) { Hairline() }
                    .overlay(alignment: .bottom) { Hairline() }
                }
                .buttonStyle(RowButton())
                .padding(.top, 34)
                Text("Die Werte sind ungefähr. Fotos schaut sich nur dein iPhone an und speichert sie nicht. Bei einem Strichcode fragt Ascend mit der Nummer die freie Datenbank Open Food Facts.")
                    .font(.footnote).foregroundStyle(Ink.soft).padding(.top, 18).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .modifier(DemoScroll())
        .modifier(TopEdge())
        .background(.black)
        .fullScreenCover(isPresented: $camera) { Shutter { d in if let d { look(d) } }.ignoresSafeArea() }
        .sheet(item: $draft) { EatSheet(draft: $0) }
        .sheet(isPresented: $ideas) { FoodView() }
        .onChange(of: picked) { _, p in
            guard let p else { return }
            picked = nil
            Task { if let d = try? await p.loadTransferable(type: Data.self) { look(d) } }
        }
        .onAppear(perform: demo)
    }

    private func demo() {
        switch Demo.value("-open") {
        case "eat-sheet": draft = Draft(bites: FoodText.read("2 Eier, 200 g Skyr, Banane").bites)
        case "eat-cup": draft = Draft(choices: Known.seen(["avocado", "juice"]), print: [1], ask: true)
        case "eat-pick": draft = Draft(choices: Known.seen(["avocado", "bread", "egg"]))
        default: break
        }
    }

    // MARK: Heute

    private var sum: some View {
        let g = today.reduce(0) { $0 + $1.protein }, n = FoodWorth.meals(today)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(Int(g.rounded()))").font(.tall(104)).lineLimit(1).contentTransition(.numericText())
                Text("g Eiweiß heute").font(.title3.weight(.semibold))
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { i in Capsule().fill(i < n ? Ink.gain : Ink.line).frame(height: 5) }
            }
            .accessibilityHidden(true)
            Text(n == 0 ? "Vier Mahlzeiten mit ordentlich Eiweiß am Tag sind ideal für Muskeln." : n == 1 ? "Eine Mahlzeit mit ordentlich Eiweiß, vier am Tag sind ideal." : n < 4 ? "\(n) Mahlzeiten mit ordentlich Eiweiß, vier am Tag sind ideal." : "Vier Mahlzeiten mit ordentlich Eiweiß. Besser geht es nicht.")
                .font(.subheadline).foregroundStyle(Ink.soft).padding(.top, 10).fixedSize(horizontal: false, vertical: true)
            if store.creatineDone {
                Label("Kreatin ist drin", systemImage: "checkmark").font(.subheadline.weight(.semibold)).foregroundStyle(Ink.gain).padding(.top, 10)
            }
        }
        .animation(.snappy, value: today)
    }

    // MARK: Eintragen

    private var enter: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                TextField("2 Eier und 200 g Skyr", text: $text)
                    .focused($typing).submitLabel(.done).onSubmit(write)
                    .padding(.horizontal, 18).frame(minHeight: 56).background(Ink.fill, in: .capsule)
                if !text.isEmpty {
                    Button(action: write) { Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold)).foregroundStyle(.black).frame(width: 56, height: 56).background(.white, in: .circle) }
                        .buttonStyle(RowButton()).accessibilityLabel("Eintragen")
                }
            }
            HStack(spacing: 10) {
                Button { trouble = nil; if Shutter.works { camera = true } else { trouble = "Hier gibt es keine Kamera." } } label: {
                    if busy { ProgressView().tint(.black) } else { Label("Scannen", systemImage: "camera.fill") }
                }
                .buttonStyle(SolidButton())
                .disabled(busy)
                PhotosPicker(selection: $picked, matching: .images) {
                    Image(systemName: "photo").font(.system(size: 18, weight: .semibold)).frame(width: 56, height: 56).background(Ink.fill, in: .circle)
                }
                .buttonStyle(RowButton())
                .accessibilityLabel("Foto aussuchen")
            }
            Text("Essen, Strichcode, Nährwerttabelle oder dein Kreatin-Becher").font(.footnote).foregroundStyle(Ink.soft)
        }
    }

    private func write() {
        let r = FoodText.read(text)
        typing = false
        trouble = nil
        guard !r.bites.isEmpty || r.creatine else {
            trouble = r.unknown.isEmpty ? nil : "„\(r.unknown.joined(separator: ", "))“ kenne ich nicht. Scann den Strichcode oder die Nährwerttabelle, dann klappt es."
            return
        }
        text = ""
        draft = Draft(bites: r.bites, creatine: r.creatine, note: r.unknown.isEmpty ? nil : "Nicht erkannt: \(r.unknown.joined(separator: ", "))")
    }

    private func look(_ data: Data) {
        busy = true
        trouble = nil
        Task {
            defer { busy = false }
            // Erst muss die Kamera ganz zu sein, vorher geht das nächste Blatt nicht auf
            try? await Task.sleep(for: .milliseconds(700))
            guard let s = await FoodEye.look(data, yes: store.data.cups ?? [], no: store.data.notCups ?? []) else { trouble = "Das Bild ließ sich nicht öffnen."; return }
            if let l = s.label {
                draft = Draft(bites: [Bite(name: "Von der Packung", grams: 100, protein100: l.protein, carbs100: l.carbs, step: 25)], print: s.print)
                return
            }
            if let c = s.code {
                switch await FoodShop.find(c) {
                case let .found(b): draft = Draft(bites: [b])
                case .unknown: trouble = "Dieses Produkt steht nicht in der Datenbank. Fotografier die Nährwerttabelle, dann nimmt Ascend die Werte von dort."
                case .offline: trouble = "Kein Internet. Fotografier die Nährwerttabelle, das geht auch ohne."
                }
                return
            }
            draft = Draft(choices: s.foods, print: s.print, ask: s.cup, note: s.foods.isEmpty && !s.cup ? "Das habe ich nicht sicher erkannt. Schreib kurz dazu, was es ist." : nil)
        }
    }

    // MARK: Liste

    @ViewBuilder private var list: some View {
        if !today.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Section_(title: "Heute").padding(.bottom, 6)
                ForEach(today.reversed()) { e in
                    Hairline()
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.name).font(.body.weight(.semibold)).lineLimit(2)
                            Text(e.at.formatted(date: .omitted, time: .shortened)).font(.subheadline).foregroundStyle(Ink.soft)
                        }
                        Spacer(minLength: 8)
                        Text("\(Int(e.protein.rounded())) g").font(.tall(30))
                        Menu {
                            Button("Nochmal", systemImage: "plus") { store.eat(e.items) }
                            Button("Löschen", systemImage: "trash", role: .destructive) { withAnimation(.snappy) { store.uneat(e) } }
                        } label: {
                            Image(systemName: "ellipsis").foregroundStyle(Ink.soft).frame(width: 44, height: 44).contentShape(.rect)
                        }
                        .accessibilityLabel("Mehr zu \(e.name)")
                    }
                    .frame(minHeight: 68)
                }
                Hairline()
            }
        }
    }
}

/// Prüfen, Mengen anpassen, eintragen
struct EatSheet: View {
    @State var draft: EatView.Draft
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var missed: String?

    private var protein: Double { draft.bites.reduce(0) { $0 + $1.protein } }
    private var carbs: Double { draft.bites.reduce(0) { $0 + $1.carbs } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if draft.ask { cup.padding(.bottom, 26) }
                    if !draft.bites.isEmpty { worth.padding(.bottom, 18) }
                    ForEach(draft.bites) { b in row(b) }
                    if draft.creatine {
                        HStack {
                            Label("Kreatin", systemImage: "checkmark.circle.fill").font(.body.weight(.semibold))
                            Spacer()
                            Text(store.creatineDone ? "heute schon drin" : Num.with(store.data.settings.creatineGrams, "g")).foregroundStyle(Ink.soft)
                        }
                        .frame(minHeight: 60)
                    }
                    if let n = draft.note ?? missed { Text(n).foregroundStyle(Ink.soft).padding(.vertical, 12).fixedSize(horizontal: false, vertical: true) }
                    if !draft.choices.isEmpty { choices.padding(.top, 10) }
                    TextField("Noch etwas dazu schreiben", text: $text).submitLabel(.done).onSubmit(add)
                        .padding(.horizontal, 18).frame(minHeight: 56).background(Ink.fill, in: .capsule).padding(.top, 22)
                    if draft.print != nil, !draft.ask, !draft.creatine {
                        Button("Das ist mein Kreatin") { withAnimation(.snappy) { mine() } }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Ink.soft).frame(maxWidth: .infinity, minHeight: 48).buttonStyle(RowButton()).padding(.top, 6)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .background(.black)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
            .toolbarBackground(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                Button("Eintragen") { save() }.buttonStyle(SolidButton()).disabled(draft.bites.isEmpty && !draft.creatine && text.isEmpty).padding(.horizontal, 24).padding(.bottom, 10)
            }
        }
    }

    // MARK: Kreatin

    private var cup: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Ist das dein Kreatin?").font(.title.weight(.bold))
            HStack(spacing: 10) {
                Button("Ja") { withAnimation(.snappy) { mine() } }.buttonStyle(SolidButton())
                Button("Nein") { withAnimation(.snappy) { draft.ask = false; if let p = draft.print { store.learn(p, cup: false) } } }.buttonStyle(SolidButton(quiet: true))
            }
        }
    }

    private func mine() {
        draft.ask = false
        draft.creatine = true
        draft.note = nil
        if let p = draft.print { store.learn(p, cup: true) }
    }

    // MARK: Essen

    private var worth: some View {
        let w = FoodWorth.of(protein: protein, carbs: carbs, trained: store.plan.done, ahead: store.plan.focus != nil && !store.plan.done, avoid: Set(store.data.avoid ?? []))
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(Int(protein.rounded()))").font(.tall(92)).contentTransition(.numericText())
                Text("g Eiweiß").font(.title3.weight(.semibold))
            }
            .accessibilityElement(children: .combine)
            Text(w.title).font(.title3.weight(.semibold)).foregroundStyle(w.strong ? Ink.gain : .white).padding(.top, 4)
            Text(w.text).foregroundStyle(Ink.soft).padding(.top, 3).fixedSize(horizontal: false, vertical: true)
        }
        .animation(.snappy, value: protein)
    }

    private func more(_ b: Bite, _ grams: Double) {
        guard let i = draft.bites.firstIndex(where: { $0.id == b.id }) else { return }
        if grams <= 0 { draft.bites.remove(at: i) } else { draft.bites[i].grams = min(3000, grams) }
    }

    private func row(_ v: Bite) -> some View {
        VStack(spacing: 0) {
            Hairline()
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(v.name).font(.body.weight(.semibold)).lineLimit(2)
                    Text("\(Num.de(v.grams, 0)) g, davon \(Num.de(v.protein, 0)) g Eiweiß").font(.subheadline).foregroundStyle(Ink.soft)
                }
                Spacer(minLength: 6)
                round("minus", "Weniger \(v.name)") { withAnimation(.snappy) { more(v, v.grams - v.step) } }
                round("plus", "Mehr \(v.name)") { withAnimation(.snappy) { more(v, v.grams + v.step) } }
            }
            .frame(minHeight: 72)
        }
    }

    private func round(_ icon: String, _ name: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Image(systemName: icon).font(.system(size: 15, weight: .semibold)).frame(width: 44, height: 44).background(Ink.fill, in: .circle) }
            .buttonStyle(RowButton()).accessibilityLabel(name)
    }

    /// Was auf dem Foto sein könnte. Du tippst an, was stimmt.
    private var choices: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(draft.bites.isEmpty ? "Was davon ist es?" : "Ist auch das dabei?").font(.title3.weight(.semibold))
            ForEach(draft.choices, id: \.name) { k in
                Button {
                    withAnimation(.snappy) { draft.bites.append(k.bite()); draft.choices.removeAll { $0 == k } }
                } label: {
                    HStack {
                        Text(k.name).font(.body.weight(.semibold))
                        Spacer()
                        Image(systemName: "plus").foregroundStyle(Ink.soft)
                    }
                    .padding(.horizontal, 18).frame(minHeight: 54).background(Ink.fill, in: .capsule)
                }
                .buttonStyle(RowButton())
            }
        }
    }

    private func add() {
        let r = FoodText.read(text)
        text = ""
        withAnimation(.snappy) {
            draft.bites += r.bites
            // Auf dem Foto war dein Becher: gleich merken
            if r.creatine { mine() }
            if !r.bites.isEmpty { draft.note = nil }
            missed = r.unknown.isEmpty ? nil : "Nicht erkannt: \(r.unknown.joined(separator: ", "))"
        }
    }

    private func save() {
        if !text.isEmpty {
            add()
            // Erst zeigen, was nicht verstanden wurde
            if missed != nil { return }
        }
        if !draft.bites.isEmpty { store.eat(draft.bites) }
        if draft.creatine, !store.creatineDone { store.toggleCreatine() }
        dismiss()
    }
}

/// Die normale Kamera vom iPhone für ein einzelnes Foto
struct Shutter: UIViewControllerRepresentable {
    var done: (Data?) -> Void
    @Environment(\.dismiss) private var dismiss

    static var works: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Hear { Hear { d in dismiss(); done(d) } }

    final class Hear: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let end: (Data?) -> Void
        init(_ end: @escaping (Data?) -> Void) { self.end = end }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            end((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { end(nil) }
    }
}
