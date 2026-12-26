import SwiftUI
import UniformTypeIdentifiers

extension Serie {
    /// CSV mit Kopfzeile; Trennzeichen ; , oder Tab, Felder auch in Anführungszeichen / CSV with header row
    static func lesen(_ d: Data) -> Serie? {
        guard var t = String(data: d, encoding: .utf8) ?? String(data: d, encoding: .windowsCP1252) else { return nil }
        if t.hasPrefix("\u{feff}") { t.removeFirst() }
        t = t.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let kopf = t.prefix { $0 != "\n" }, trenner = [";", "\t", ","].max { a, b in kopf.filter { $0 == a }.count < kopf.filter { $0 == b }.count }! as Character
        var alle: [[String]] = [], zeile: [String] = [], feld = "", zitat = false, z = Array(t), i = 0
        if z.last != "\n" { z.append("\n") }
        while i < z.count {
            let c = z[i]
            if zitat { if c == "\"" { if i + 1 < z.count, z[i + 1] == "\"" { feld.append(c); i += 1 } else { zitat = false } } else { feld.append(c) } }
            else if c == "\"" && feld.isEmpty { zitat = true }
            else if c == trenner { zeile.append(feld); feld = "" }
            else if c == "\n" { zeile.append(feld); feld = ""; if zeile.contains(where: { !$0.isEmpty }) { alle.append(zeile) }; zeile = [] }
            else { feld.append(c) }
            i += 1
        }
        guard alle.count > 1 else { return nil }
        return Serie(spalten: alle[0].map { $0.trimmingCharacters(in: .whitespaces) }, zeilen: Array(alle.dropFirst()))
    }
    func werte(_ i: Int) -> [String: String] {
        guard zeilen.indices.contains(i) else { return [:] }
        return Dictionary(zip(spalten, zeilen[i] + Array(repeating: "", count: max(0, spalten.count - zeilen[i].count)))) { a, _ in a }
    }
}

struct Druckfenster: View {
    @Binding var e: Etikett
    let name: String
    @Environment(\.dismiss) private var zu
    @ObservedObject private var d = Drucker.geteilt
    @State private var kopien = 1
    @State private var anzahl = 1
    @State private var start = 1
    @State private var von = 1
    @State private var bis = 1
    @State private var seite = 0
    private var serie: Bool { !e.serie.zeilen.isEmpty }
    private var werte: [Werte] {
        if serie { let u = min(max(von, 1), e.serie.zeilen.count), o = min(max(bis, u), e.serie.zeilen.count); return (u...o).map { Werte(felder: e.serie.werte($0 - 1), nr: start + $0 - u) } }
        return (0..<min(max(anzahl, 1), 500)).map { Werte(nr: start + $0) }
    }
    private var zaehlt: Bool { e.elemente.contains { $0.text.range(of: #"\{(nr|no)(:\d+)?\}"#, options: [.regularExpression, .caseInsensitive]) != nil } }
    var body: some View {
        let w = werte, s = min(seite, w.count - 1)
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                if let b = Zeichner.vorschau(e, w[s]) {
                    Image(decorative: b, scale: 1).resizable().interpolation(.high).aspectRatio(contentMode: .fit).background(.white)
                        .clipShape(RoundedRectangle(cornerRadius: e.r.rund ? 500 : 5)).shadow(radius: 3).frame(maxHeight: 230)
                }
                if w.count > 1 { HStack {
                    Button { seite = max(s - 1, 0) } label: { Image(systemName: "chevron.left") }.disabled(s == 0).accessibilityLabel(T("Voriges", "Previous"))
                    Text(T("\(s + 1) von \(w.count)", "\(s + 1) of \(w.count)")).monospacedDigit()
                    Button { seite = min(s + 1, w.count - 1) } label: { Image(systemName: "chevron.right") }.disabled(s == w.count - 1).accessibilityLabel(T("Nächstes", "Next"))
                }.buttonStyle(.borderless) }
            }.padding(20).frame(maxWidth: .infinity).background(.quaternary.opacity(0.5))
            Form {
                LabeledContent(T("Eingelegte Rolle", "Loaded roll"), value: e.r.titel)
                if serie {
                    LabeledContent(T("Zeilen der Liste", "List rows")) { HStack { zahl($von); Text(T("bis", "to")); zahl($bis) } }
                } else if zaehlt { LabeledContent(T("Etiketten", "Labels")) { zahl($anzahl) } }
                if zaehlt { LabeledContent(T("Erste Nummer", "First number")) { zahl($start) } }
                LabeledContent(T("Kopien je Etikett", "Copies of each")) { HStack { zahl($kopien); Stepper("", value: $kopien, in: 1...999).labelsHidden() } }
                Picker(T("Druckart", "Print mode"), selection: $e.foto) { Text(T("Text und Codes (scharf)", "Text and codes (sharp)")).tag(false); Text(T("Foto (Halbtöne)", "Photo (halftones)")).tag(true) }
            }.formStyle(.grouped).scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
            HStack {
                Text(d.stand).font(.callout).foregroundStyle(.secondary).lineLimit(3)
                Spacer()
                Button(T("Schließen", "Close")) { zu() }.keyboardShortcut(.cancelAction)
                if d.eingerichtet {
                    Button(T("Drucken", "Print")) { Task { if await d.drucken(e, w, kopien: min(max(kopien, 1), 999), name: name), !d.getrennt { zu() } } }.keyboardShortcut(.defaultAction).disabled(d.beschaeftigt)
                } else {
                    Button(T("Treiber einrichten …", "Set up driver …")) { Task { await d.einrichten() } }.keyboardShortcut(.defaultAction).disabled(d.beschaeftigt)
                }
            }.padding(16)
        }.frame(width: 520).onAppear { bis = max(e.serie.zeilen.count, 1); d.stand = "" }.task { await d.pruefen() }
    }
    private func zahl(_ b: Binding<Int>) -> some View { TextField("", value: b, format: .number.grouping(.never)).labelsHidden().multilineTextAlignment(.trailing).frame(width: 60) }
}
