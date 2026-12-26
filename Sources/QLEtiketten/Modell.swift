import SwiftUI
import UniformTypeIdentifiers

/// Text in der Sprache des Systems: deutsch, sonst englisch. / German if the system is German, otherwise English.
let deutsch = Locale.preferredLanguages.first?.hasPrefix("de") ?? false
func T(_ de: String, _ en: String) -> String { deutsch ? de : en }

let punkteJeMM: CGFloat = 300 / 25.4

/// Eine Rolle für den QL-500. Maße in Druckpunkten (300 dpi), gleich mit treiber/ppd.py. / A roll, sizes in dots, same as treiber/ppd.py.
struct Rolle: Identifiable, Hashable {
    let id: String, mmB: Int, mmL: Int, b: Int, l: Int, randQ: Int, randL: Int, nummer: String
    var endlos: Bool { mmL == 0 }
    var rund: Bool { id.hasPrefix("d") }
    var titel: String {
        rund ? "\(mmB) mm \(T("rund", "round")) · \(nummer)" : endlos ? "\(mmB) mm \(T("endlos", "continuous")) · \(nummer)" : "\(mmB) × \(mmL) mm · \(nummer)"
    }
    static let alle: [Rolle] = [
        ("29x90", 29, 90, 342, 1061, 18, 35, "DK-11201"), ("38x90", 38, 90, 449, 1061, 18, 35, "DK-11208"), ("62x100", 62, 100, 732, 1179, 18, 35, "DK-11202"),
        ("62x29", 62, 29, 732, 341, 18, 35, "DK-11209"), ("52x29", 52, 29, 614, 341, 18, 35, "DK-11226"), ("39x48", 39, 48, 461, 565, 18, 35, "DK-11220"),
        ("17x54", 17, 54, 201, 636, 18, 35, "DK-11204"), ("17x87", 17, 87, 201, 1026, 18, 35, "DK-11203"), ("23x23", 23, 23, 272, 272, 18, 35, "DK-11221"),
        ("d12", 12, 12, 142, 142, 24, 24, "DK-11219"), ("d24", 24, 24, 284, 284, 24, 24, "DK-11218"), ("d58", 58, 58, 688, 688, 35, 35, "DK-11207"),
        ("12endlos", 12, 0, 142, 1181, 18, 35, "DK-22214"), ("29endlos", 29, 0, 342, 1181, 18, 35, "DK-22210"), ("38endlos", 38, 0, 449, 1181, 18, 35, "DK-22225"),
        ("50endlos", 50, 0, 590, 1181, 18, 35, "DK-22223"), ("54endlos", 54, 0, 638, 1181, 24, 35, "DK-N55224"), ("62endlos", 62, 0, 732, 1181, 18, 35, "DK-22205"),
    ].map { Rolle(id: $0.0, mmB: $0.1, mmL: $0.2, b: $0.3, l: $0.4, randQ: $0.5, randL: $0.6, nummer: $0.7) }
}

enum Art: String, Codable { case text, code, bild, rechteck, ellipse, linie }
enum CodeArt: String, Codable, CaseIterable { case qr, code128, ean13
    var titel: String { switch self { case .qr: "QR-Code"; case .code128: "Code 128"; case .ean13: "EAN-13" } } }
enum Lage: String, Codable, CaseIterable { case links, mitte, rechts }
enum Hoehe: String, Codable, CaseIterable { case oben, mitte, unten }

/// Ein Objekt auf dem Etikett; Maße in mm ab oben links, Schrift in Punkt. / An object on the label, millimetres from top left.
struct Element: Codable, Identifiable, Equatable {
    var id = UUID()
    var art: Art
    var x = 5.0, y = 5.0, b = 40.0, h = 10.0, drehung = 0.0
    var text = ""
    var schrift = "Helvetica", groesse = 14.0, fett = false, kursiv = false, einpassen = false
    var lage = Lage.links, hoehe = Hoehe.mitte
    var code = CodeArt.qr, klartext = true
    var strich = 0.5, gefuellt = false, radius = 0.0
    var bild: Data?
    var vorlage: QRVorlage?      // nur QR-Codes, ersetzt text / QR codes only, replaces text
    var rahmen: CGRect { CGRect(x: x, y: y, width: b, height: h) }
    var titel: String {
        switch art {
        case .text: text.isEmpty ? "Text" : String(text.prefix(30)); case .code: code == .qr && vorlage != nil ? "QR-Code: \(vorlage!.art.titel)" : code.titel; case .bild: T("Bild", "Image")
        case .rechteck: T("Rechteck", "Rectangle"); case .ellipse: "Ellipse"; case .linie: T("Linie", "Line")
        }
    }
}

struct Serie: Codable, Equatable { var spalten: [String] = [], zeilen: [[String]] = [] }

struct Etikett: Codable, Equatable {
    var version = 1
    var rolle = "29x90"
    var laenge = 90.0            // mm, nur Endlosband / continuous tape only
    var laengeAuto = false
    var quer = true
    var foto = false
    var elemente: [Element] = []
    var serie = Serie()

    var r: Rolle { Rolle.alle.first { $0.id == rolle } ?? Rolle.alle[0] }
    /// Länge in Druckpunkten; auf Endlosband 25,4 mm bis 1 m. / Length in dots.
    var punkteLang: Int {
        guard r.endlos else { return r.l }
        var mm = laenge
        if laengeAuto { mm = (elemente.map { let k = $0.huelle; return Double(quer ? k.maxX : k.maxY) }.max() ?? 25) + 3 }
        return Int((min(max(mm.isFinite ? mm : 90, 25.4), 999) * punkteJeMM).rounded())
    }
    /// Größe, wie man sie bearbeitet, in Druckpunkten / size as edited, in dots
    var groesse: CGSize { quer ? CGSize(width: punkteLang, height: r.b) : CGSize(width: r.b, height: punkteLang) }
    var mm: CGSize { CGSize(width: groesse.width / punkteJeMM, height: groesse.height / punkteJeMM) }
    /// Bedruckbarer Bereich in mm / printable area
    var druckbar: CGRect {
        let q = CGFloat(r.randQ) / punkteJeMM, l = CGFloat(r.randL) / punkteJeMM
        return CGRect(origin: .zero, size: mm).insetBy(dx: quer ? l : q, dy: quer ? q : l)
    }
}

extension Element {
    /// Umgebendes Rechteck nach der Drehung / bounding box after rotation
    var huelle: CGRect {
        let m = CGPoint(x: rahmen.midX, y: rahmen.midY)
        return rahmen.applying(CGAffineTransform(translationX: m.x, y: m.y).rotated(by: drehung * .pi / 180).translatedBy(x: -m.x, y: -m.y))
    }
}

extension UTType { static let etikett = UTType(exportedAs: "io.github.twiederh.ql-etikett", conformingTo: .json) }

struct Dokument: FileDocument {
    static var readableContentTypes: [UTType] { [.etikett] }
    var e = Etikett()
    init() { e.elemente = [Element(art: .text, x: 5, y: 7, b: 80, h: 15, text: T("Neues Etikett", "New label"), groesse: 28, lage: .mitte)] }
    init(configuration: ReadConfiguration) throws { try self.init(daten: configuration.file.regularFileContents ?? Data()) }
    init(daten: Data) throws { e = try JSONDecoder().decode(Etikett.self, from: daten) }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let j = JSONEncoder(); j.outputFormatting = [.prettyPrinted, .sortedKeys]
        return FileWrapper(regularFileWithContents: try j.encode(e))
    }
}
