import SwiftUI

@main enum Start {
    static func main() {
        let a = CommandLine.arguments
        if a.count > 1, ["--pdf", "--png", "--optionen"].contains(a[1]) { exit(befehl(a)) }
        EtikettenApp.main()
    }
    /// Ohne Fenster: QLEtiketten --pdf|--png <datei.etikett> <ziel>  |  --optionen <datei.etikett>
    static func befehl(_ a: [String]) -> Int32 {
        do {
            guard a.count > 2 else { print("--pdf|--png <etikett> <ziel>"); return 2 }
            let e = try Dokument(daten: Data(contentsOf: URL(fileURLWithPath: a[2]))).e
            if a[1] == "--optionen" { print(Drucker.optionen(e).joined(separator: " ")); return 0 }
            guard a.count > 3 else { return 2 }
            let w = e.serie.zeilen.isEmpty ? [Werte()] : e.serie.zeilen.indices.map { Werte(felder: e.serie.werte($0), nr: $0 + 1) }, ziel = URL(fileURLWithPath: a[3])
            if a[1] == "--pdf" { try Zeichner.pdf(e, w).write(to: ziel) }
            else if let b = Zeichner.vorschau(e, w[0]) { try NSBitmapImageRep(cgImage: b).representation(using: .png, properties: [:])?.write(to: ziel) }
            return 0
        } catch { print(error.localizedDescription); return 1 }
    }
}

struct EtikettenApp: App {
    var body: some Scene {
        DocumentGroup(newDocument: Dokument()) { f in
            Editor(e: f.$document.e, name: f.fileURL?.deletingPathExtension().lastPathComponent ?? T("Etikett", "Label"))
        }
        .defaultSize(width: 1080, height: 640)
        .commands { Befehle() }
        Settings { DruckerEinstellung() }
    }
}

struct Aktionen { var drucken: () -> Void, verdoppeln: () -> Void, vorn: () -> Void, hinten: () -> Void, auswahl: Bool }
struct AktionenKey: FocusedValueKey { typealias Value = Aktionen }
extension FocusedValues { var aktionen: Aktionen? { get { self[AktionenKey.self] } set { self[AktionenKey.self] = newValue } } }

struct Befehle: Commands {
    @FocusedValue(\.aktionen) private var a
    var body: some Commands {
        CommandGroup(replacing: .printItem) { Button(T("Drucken …", "Print …")) { a?.drucken() }.keyboardShortcut("p").disabled(a == nil) }
        CommandMenu(T("Objekt", "Object")) {
            Button(T("Duplizieren", "Duplicate")) { a?.verdoppeln() }.keyboardShortcut("d").disabled(a?.auswahl != true)
            Button(T("Ganz nach vorn", "Bring to front")) { a?.vorn() }.keyboardShortcut("]").disabled(a?.auswahl != true)
            Button(T("Ganz nach hinten", "Send to back")) { a?.hinten() }.keyboardShortcut("[").disabled(a?.auswahl != true)
        }
    }
}
