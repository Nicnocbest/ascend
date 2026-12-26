import SwiftUI

/// Auf Home, wenn Ascend morgen oder heute abläuft und noch nichts gesichert ist
struct BackupCard: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        if Expiry.due(Install.ends, saved: store.data.settings.saved, now: Date()), let end = Install.ends {
            Button { Way.shared.open = .backup } label: {
                HStack(spacing: 14) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 20, weight: .semibold))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ascend \(Expiry.text(end, now: Date()).lowercasedFirst)").font(.body.weight(.semibold))
                        Text("Speicher vorher deine Sicherung.").font(.subheadline).opacity(0.7)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.5)
                }
                .multilineTextAlignment(.leading)
                .foregroundStyle(.black)
                .padding(18)
                .background(.white, in: .rect(cornerRadius: 24))
                .contentShape(.rect)
            }
            .buttonStyle(RowButton())
            .padding(.bottom, 18)
        }
    }
}

private extension String {
    /// „Läuft morgen ab“ mitten im Satz
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}

/// Öffnet sich aus der Erinnerung am Tag vor dem Ablauf. Ein Knopf, und danach steht da, was als Nächstes kommt.
struct BackupView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var file: BackupFile?
    @State private var saving = false
    @State private var failed: String?

    private var saved: Bool { Install.ends.map { Expiry.safe(store.data.settings.saved, for: $0) } ?? (store.data.settings.saved != nil) }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                Image(systemName: saved ? "checkmark" : "square.and.arrow.up").font(.system(size: 34, weight: .semibold)).foregroundStyle(saved ? .black : .white)
                    .frame(width: 84, height: 84).background(saved ? Color.white : Ink.fill, in: .circle).contentTransition(.symbolEffect(.replace)).accessibilityHidden(true)
                Text(saved ? "Gesichert" : "Erst sichern").font(.system(size: 40, weight: .bold)).padding(.top, 26).accessibilityAddTraits(.isHeader)
                Text(text).font(.title3).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                Spacer()
                if let failed { Text(failed).foregroundStyle(Ink.gain).padding(.bottom, 14) }
                if saved {
                    Button("Fertig") { dismiss() }.buttonStyle(SolidButton())
                    Button("Nochmal speichern", action: save).buttonStyle(SolidButton(quiet: true)).padding(.top, 10)
                } else {
                    Button("Sicherung speichern", action: save).buttonStyle(SolidButton())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
            .background(.black)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } } }
            .fileExporter(isPresented: $saving, document: file, contentType: BackupFile.type, defaultFilename: "Ascend \(store.today.iso)") { r in
                file = nil
                if case .failure = r { failed = "Das hat nicht geklappt. Versuch es nochmal." } else { failed = nil; withAnimation { BackupFile.done(store) } }
            }
            .sensoryFeedback(.success, trigger: saved) { _, now in now }
        }
    }

    private var text: String {
        if saved { return "Jetzt kannst du Ascend am PC neu aufspielen." }
        let when = Install.ends.map { "Ascend \(Expiry.text($0, now: Date()).lowercasedFirst). " } ?? ""
        return when + "Deine Fotos und Werte liegen nur auf diesem iPhone. Speicher sie in iCloud Drive oder einer anderen Cloud."
    }

    private func save() {
        do { file = try BackupFile(store); saving = true } catch { failed = "Die Sicherung ließ sich nicht erstellen." }
    }
}
