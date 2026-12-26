import SwiftUI

/// Entfernt Brothers Software mit brother-entfernen.command aus der App / removes Brother's software using the bundled brother-entfernen.command
struct BrotherEntfernen: View {
    @Environment(\.dismiss) private var zu
    @State private var text = ""
    @State private var laeuft = true
    @State private var kann = false
    private static let werkzeug = Bundle.main.path(forResource: "brother-entfernen.command", ofType: nil)
    private static let sprache = deutsch ? "de" : "en"
    /// Diese Ordner schützt macOS auch vor Administratoren / macOS protects these even from administrators
    private static var geschuetzt: [URL] {
        ["Library/Containers/com.brother.PtouchEditor", "Library/Group Containers/group.com.brother.label.data"]
            .map { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent($0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(T("Brother-Software entfernen", "Remove Brother software")).font(.headline)
            ScrollView { Text(text).font(.callout).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(10) }
                .background(Color(nsColor: .textBackgroundColor)).overlay { if laeuft { ProgressView() } }
            if kann { Text(T("Alles kommt in den Papierkorb. QL-Etiketten, sein Drucker und eigene .lbx-Dateien bleiben. macOS fragt nach einem Administrator.",
                             "Everything goes to the Trash. QL-Etiketten, its printer and your own .lbx files stay. macOS asks for an administrator.")).font(.callout).foregroundStyle(.secondary) }
            HStack {
                Spacer()
                Button(kann ? T("Abbrechen", "Cancel") : T("Schließen", "Close")) { zu() }.keyboardShortcut(.cancelAction).disabled(laeuft)
                if kann { Button(T("In den Papierkorb legen", "Move to Trash"), role: .destructive) { Task { await entfernen() } }.disabled(laeuft) }
            }
        }.padding(20).frame(width: 560, height: 420).task { await zeigen() }
    }
    private func zeigen() async {
        defer { laeuft = false }
        guard let w = Self.werkzeug else { text = T("Das Werkzeug fehlt in der App.", "The tool is missing from the app."); return }
        let (code, t) = await Drucker.lauf("/usr/bin/env", ["BROTHER_SPRACHE=\(Self.sprache)", "/bin/zsh", w, "--zeigen"])
        text = t; kann = code == 0 && t.contains("\n")            // einzeilig: „Nichts mehr da.“ / single line: nothing left
        if code == 0 && !kann { text = T("Auf diesem Mac ist keine Brother-Software für QL- oder PT-Drucker.", "There is no Brother software for QL or PT printers on this Mac.") }
    }
    private func entfernen() async {
        guard let w = Self.werkzeug else { return }
        laeuft = true; defer { laeuft = false }
        let (code, t) = await Drucker.verwalter("SUDO_USER=\(Drucker.q(NSUserName())) BROTHER_SPRACHE=\(Self.sprache) /bin/zsh \(Drucker.q(w)) --ja 2>&1; true",
            T("QL-Etiketten möchte Brothers Software in den Papierkorb legen.", "QL-Etiketten wants to move Brother’s software to the Trash."))
        if code != 0 { text = t.contains("-128") ? T("Abgebrochen, nichts geändert.", "Cancelled, nothing changed.") : t; kann = false; return }
        text = t; kann = false
        guard t.contains(T("Nur teilweise", "Only partly")) else { return }
        for u in Self.geschuetzt { try? FileManager.default.trashItem(at: u, resultingItemURL: nil) }
        let rest = Self.geschuetzt
        if rest.isEmpty { let (_, n) = await Drucker.lauf("/usr/bin/env", ["BROTHER_SPRACHE=\(Self.sprache)", "/bin/zsh", w, "--zeigen"])
            if !n.contains("\n") { text = T("Fertig. Alles liegt im Papierkorb.", "Done. Everything is in the Trash.") } else { text = n }
        } else {
            text += "\n\n" + T("Diese Ordner schützt macOS. Sie sind im Finder markiert, leg sie dort mit ⌘⌫ in den Papierkorb:", "macOS protects these folders. They are selected in Finder, move them to the Trash there with ⌘⌫:") + "\n" + rest.map(\.path).joined(separator: "\n")
            NSWorkspace.shared.activateFileViewerSelecting(rest)
        }
    }
}
