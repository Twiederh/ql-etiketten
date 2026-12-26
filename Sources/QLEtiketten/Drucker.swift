import SwiftUI

/// Druckwarteschlange und eigener Treiber für den QL-500 / print queue and own driver for the QL-500
@MainActor final class Drucker: ObservableObject {
    static let name = "QL500_Etiketten", ordner = "/Library/Printers/QL-Etiketten"
    static let geteilt = Drucker()
    @Published private(set) var eingerichtet = false
    @Published private(set) var veraltet = false
    @Published private(set) var getrennt = false
    @Published private(set) var beschaeftigt = false
    @Published var stand = ""

    private static func quelle(_ n: String) -> String? { Bundle.main.path(forResource: n, ofType: nil) }

    func pruefen() async {
        let (code, _) = await Self.lauf("/usr/bin/lpstat", ["-v", Self.name]); eingerichtet = code == 0
        let neu = Self.quelle("rastertoql500")
        veraltet = eingerichtet && neu != nil && !FileManager.default.contentsEqual(atPath: neu!, andPath: Self.ordner + "/rastertoql500")
        let (_, o) = await Self.lauf("/usr/bin/lpoptions", ["-p", Self.name]); getrennt = o.contains("offline-report")
    }

    /// Adresse des Druckers: angeschlossen oder aus einer schon eingerichteten Warteschlange / connected, or taken from an existing queue
    private func adresse() async -> String? {
        for (p, a) in [("/usr/sbin/lpinfo", ["-v"]), ("/usr/bin/lpstat", ["-v"])] {
            let (_, t) = await Self.lauf(p, a)
            if let r = t.range(of: #"usb://Brother/QL-500[A-Za-z0-9?=&%._-]*"#, options: .regularExpression) { return String(t[r]) }
        }
        return nil
    }

    func einrichten() async {
        beschaeftigt = true; defer { beschaeftigt = false }
        guard let f = Self.quelle("rastertoql500"), let ppd = Self.quelle("QL-500.ppd"), let bild = Self.quelle("QL.icns") else { stand = T("Die Treiberdateien fehlen in der App.", "The driver files are missing from the app."); return }
        stand = T("Drucker wird gesucht …", "Looking for the printer …")
        guard let a = await adresse() else { stand = T("Kein QL-500 gefunden. Ist er eingeschaltet und per USB angeschlossen?", "No QL-500 found. Is it switched on and connected via USB?"); return }
        let o = Self.ordner, z = o + "/rastertoql500"
        // cat statt cp: übernimmt die Download-Markierung nicht, mit der macOS den Filter aufhalten könnte
        await alsVerwalter("/bin/mkdir -p \(Self.q(o)) && /bin/rm -f \(Self.q(z)) && /bin/cat \(Self.q(f)) > \(Self.q(z)) && /bin/cat \(Self.q(bild)) > \(Self.q(o + "/QL-500.icns")) && /usr/sbin/chown -R root:wheel \(Self.q(o)) && /bin/chmod 755 \(Self.q(o)) \(Self.q(z)) && /bin/chmod 644 \(Self.q(o + "/QL-500.icns")) && /usr/sbin/lpadmin -p \(Self.name) -E -v \(Self.q(a)) -P \(Self.q(ppd)) -D 'Brother QL-500 (QL-Etiketten)' -o printer-is-shared=false -o printer-error-policy=retry-current-job")
        if eingerichtet && !veraltet { stand = T("Eingerichtet.", "Set up.") }
    }
    func entfernen() async {
        beschaeftigt = true; defer { beschaeftigt = false }
        await alsVerwalter("/usr/sbin/lpadmin -x \(Self.name); /bin/rm -f \(Self.q(Self.ordner + "/rastertoql500")) \(Self.q(Self.ordner + "/QL-500.icns")); /bin/rmdir \(Self.q(Self.ordner)) 2>/dev/null; true")
        if !eingerichtet { stand = T("Entfernt.", "Removed.") }
    }

    func drucken(_ e: Etikett, _ werte: [Werte], kopien: Int, name: String) async -> Bool {
        beschaeftigt = true; defer { beschaeftigt = false }
        let datei = FileManager.default.temporaryDirectory.appendingPathComponent("etikett-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: datei) }
        do { try Zeichner.pdf(e, werte).write(to: datei) } catch { stand = error.localizedDescription; return false }
        let (code, t) = await Self.lauf("/usr/bin/lp", ["-d", Self.name, "-n", String(kopien), "-t", name] + Self.optionen(e) + [datei.path])
        await pruefen()
        stand = code != 0 ? T("Drucken gescheitert: ", "Printing failed: ") + t
            : getrennt ? T("Der Auftrag wartet: Der QL-500 ist aus oder nicht angeschlossen.", "The job is waiting: the QL-500 is off or not connected.")
            : T("An den Drucker geschickt.", "Sent to the printer.")
        return code == 0
    }
    nonisolated static func optionen(_ e: Etikett) -> [String] {
        let g = e.r.endlos ? String(format: "Custom.%.2fx%.2f", locale: Locale(identifier: "en_US_POSIX"), Double(e.r.b) * 0.24, Double(e.punkteLang) * 0.24) : e.rolle
        return ["-o", "PageSize=\(g)", "-o", "QLRaster=\(e.foto ? "Photo" : "Text")"]
    }

    nonisolated static func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
    private func alsVerwalter(_ b: String) async {
        stand = ""
        let (code, t) = await Self.verwalter(b, T("QL-Etiketten möchte den Druckertreiber für den Brother QL-500 einrichten oder entfernen.", "QL-Etiketten wants to set up or remove the printer driver for the Brother QL-500."))
        await pruefen()
        if code != 0 { stand = t.contains("-128") ? T("Abgebrochen.", "Cancelled.") : T("Das hat nicht geklappt: ", "Something went wrong: ") + t }
    }
    /// Befehl als Administrator, macOS fragt nach dem Kennwort / run as administrator, macOS asks for the password
    nonisolated static func verwalter(_ b: String, _ frage: String) async -> (Int32, String) {
        await lauf("/usr/bin/osascript", ["-e", "on run a", "-e", "do shell script (item 1 of a) with prompt (item 2 of a) with administrator privileges without altering line endings", "-e", "end run", b, frage])
    }
    nonisolated static func lauf(_ pfad: String, _ args: [String]) async -> (Int32, String) {
        await Task.detached {
            let p = Process(), r = Pipe(); p.executableURL = URL(fileURLWithPath: pfad); p.arguments = args; p.standardOutput = r; p.standardError = r
            do { try p.run() } catch { return (-1, error.localizedDescription) }
            let d = r.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
            return (p.terminationStatus, String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines))
        }.value
    }
}

struct DruckerEinstellung: View {
    @ObservedObject private var d = Drucker.geteilt
    @State private var brother = false
    var body: some View {
        Form {
            Section {
                LabeledContent {
                    if d.veraltet { Button(T("Aktualisieren", "Update")) { Task { await d.einrichten() } } }
                    if d.eingerichtet { Button(T("Entfernen", "Remove")) { Task { await d.entfernen() } } }
                    else { Button(T("Einrichten", "Set up")) { Task { await d.einrichten() } } }
                } label: {
                    Text("Brother QL-500")
                    Text(d.stand.isEmpty ? T("Eigener Druckertreiber für Apple-Chips, auch für andere Programme. macOS fragt nach einem Administrator. Brothers Treiber bleibt unverändert.",
                                             "Own printer driver for Apple silicon, also available to other apps. macOS asks for an administrator. Brother’s driver stays untouched.") : d.stand)
                }.disabled(d.beschaeftigt)
            }
            Section {
                LabeledContent { Button(T("Entfernen …", "Remove …")) { brother = true } } label: {
                    Text(T("Brother-Software", "Brother software"))
                    Text(T("Legt Brothers Treiber, den P-touch Editor und die Update Software in den Papierkorb. Erst kommt eine Liste.", "Moves Brother’s driver, P-touch Editor and the update software to the Trash. Shows a list first."))
                }
            }
        }.formStyle(.grouped).frame(width: 480, height: 270).sheet(isPresented: $brother) { BrotherEntfernen() }.task { await d.pruefen() }
    }
}
