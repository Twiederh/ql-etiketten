import AppKit
import CoreImage

/// Werte für die Platzhalter {Spalte}, {nr}, {nr:3}, {datum}, {zeit}
struct Werte {
    var felder: [String: String] = [:], nr = 1
    static let jetzt = Werte()
    func einsetzen(_ s: String) -> String {
        guard s.contains("{") else { return s }
        var aus = "", rest = Substring(s)
        while let a = rest.firstIndex(of: "{") {
            aus += rest[..<a]
            guard let z = rest[a...].firstIndex(of: "}") else { return aus + rest[a...] }
            let n = String(rest[rest.index(after: a)..<z])
            aus += wert(n) ?? "{\(n)}"; rest = rest[rest.index(after: z)...]
        }
        return aus + rest
    }
    private func wert(_ n: String) -> String? {
        if let w = felder[n] ?? felder.first(where: { $0.key.lowercased() == n.lowercased() })?.value { return w }
        let t = n.lowercased().split(separator: ":")
        switch t.first {
        case "nr", "no": let s = String(nr), st = t.count > 1 ? min(Int(t[1]) ?? 0, 20) : 0; return String(repeating: "0", count: max(0, st - s.count)) + s
        case "datum", "date": return Date.now.formatted(date: .numeric, time: .omitted)
        case "zeit", "time": return Date.now.formatted(date: .omitted, time: .shortened)
        default: return nil
        }
    }
}

/// Strichcodes als Raster aus Modulen, damit jeder Strich auf ganze Druckpunkte fällt / barcodes as module grids, aligned to printer dots
struct Module { let b: Int, h: Int, an: [Bool]
    static func bauen(_ art: CodeArt, _ text: String) -> (Module, klartext: String)? {
        switch art {
        case .ean13: return ean(text)
        case .qr: return filter("CIQRCodeGenerator", Data(text.utf8), ["inputCorrectionLevel": "M"]).map { ($0, text) }
        case .code128:
            guard !text.isEmpty, text.count <= 80, let d = text.data(using: .ascii), let m = filter("CICode128BarcodeGenerator", d, ["inputQuietSpace": 0, "inputBarcodeHeight": 1]) else { return nil }
            return (Module(b: m.b, h: 1, an: Array(m.an.prefix(m.b))), text)
        }
    }
    private static let ci = CIContext(options: [.useSoftwareRenderer: true, .workingColorSpace: NSNull()])
    private static func filter(_ name: String, _ d: Data, _ w: [String: Any]) -> Module? {
        guard !d.isEmpty, let f = CIFilter(name: name) else { return nil }
        f.setValue(d, forKey: "inputMessage"); for (k, v) in w { f.setValue(v, forKey: k) }
        guard let bild = f.outputImage, bild.extent.width >= 1, bild.extent.width < 3000 else { return nil }
        let b = Int(bild.extent.width), h = Int(bild.extent.height); var p = [UInt8](repeating: 255, count: b * h * 4)
        ci.render(bild, toBitmap: &p, rowBytes: b * 4, bounds: bild.extent, format: .RGBA8, colorSpace: nil)
        return Module(b: b, h: h, an: (0..<b * h).map { p[$0 * 4] < 128 })
    }
    static func ean(_ s: String) -> (Module, klartext: String)? {
        var z = s.filter { !$0.isWhitespace }.compactMap(\.wholeNumberValue)
        guard z.count == s.filter({ !$0.isWhitespace }).count, z.count == 12 || z.count == 13 else { return nil }
        let summe = z.prefix(12).enumerated().reduce(0) { $0 + $1.element * ($1.offset % 2 == 0 ? 1 : 3) }, pruef = (10 - summe % 10) % 10
        if z.count == 12 { z.append(pruef) } else if z[12] != pruef { return nil }
        let L = ["0001101", "0011001", "0010011", "0111101", "0100011", "0110001", "0101111", "0111011", "0110111", "0001011"]
        let muster = ["LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG", "LGGLLG", "LGGGLL", "LGLGLG", "LGLGGL", "LGGLGL"][z[0]]
        func R(_ i: Int) -> String { String(L[i].map { $0 == "0" ? "1" : "0" }) }
        var bits = "101"
        for (i, m) in muster.enumerated() { bits += m == "L" ? L[z[i + 1]] : String(R(z[i + 1]).reversed()) }
        bits += "01010"; for i in 7..<13 { bits += R(z[i]) }; bits += "101"
        return (Module(b: 95, h: 1, an: bits.map { $0 == "1" }), z.map(String.init).joined())
    }
}

enum Zeichner {
    /// Zeichnet ein Etikett; 1 Einheit = 1 Druckpunkt, Ursprung oben links. / 1 unit = 1 dot, origin top left.
    static func etikett(_ e: Etikett, _ w: Werte, _ c: CGContext) { for x in e.elemente { element(x, w, c) } }

    static func element(_ x: Element, _ w: Werte, _ c: CGContext) {
        let d = punkteJeMM
        c.saveGState(); defer { c.restoreGState() }
        let viertel = x.drehung.truncatingRemainder(dividingBy: 90) == 0
        c.translateBy(x: (x.x + x.b / 2) * d, y: (x.y + x.h / 2) * d); c.rotate(by: x.drehung * .pi / 180)
        let r = CGRect(x: -x.b * d / 2, y: -x.h * d / 2, width: x.b * d, height: x.h * d), s = max(x.strich * d, 1)
        c.setFillColor(gray: 0, alpha: 1); c.setStrokeColor(gray: 0, alpha: 1); c.setLineWidth(s)
        switch x.art {
        case .linie: c.fill(CGRect(x: r.minX, y: -s / 2, width: r.width, height: s))
        case .rechteck, .ellipse:
            let i = x.gefuellt ? r : r.insetBy(dx: min(s, r.width) / 2, dy: min(s, r.height) / 2), rad = min(x.radius * d, i.width / 2, i.height / 2)
            c.addPath(x.art == .ellipse ? CGPath(ellipseIn: i, transform: nil) : CGPath(roundedRect: i, cornerWidth: max(rad, 0), cornerHeight: max(rad, 0), transform: nil))
            c.drawPath(using: x.gefuellt ? .fill : .stroke)
        case .bild:
            guard let b = Bildlager.bild(x), b.width > 0 else { hinweis(T("Kein Bild", "No image"), r, c); return }
            let f = min(r.width / CGFloat(b.width), r.height / CGFloat(b.height)), g = CGSize(width: CGFloat(b.width) * f, height: CGFloat(b.height) * f)
            c.interpolationQuality = .high; c.scaleBy(x: 1, y: -1)
            c.draw(b, in: CGRect(x: -g.width / 2, y: -g.height / 2, width: g.width, height: g.height))
        case .text: text(w.einsetzen(x.text), x, r, c)
        case .code: code(x, w.einsetzen(x.text), r, viertel, c)
        }
    }

    private static func code(_ x: Element, _ t: String, _ r: CGRect, _ viertel: Bool, _ c: CGContext) {
        guard let (m, klar) = Module.bauen(x.code, t) else {
            hinweis(x.code == .ean13 ? T("12 oder 13 Ziffern", "12 or 13 digits") : T("Inhalt fehlt oder geht nicht", "Content missing or invalid"), r, c); return
        }
        let zeile: CGFloat = x.code != .qr && x.klartext ? min(r.height * 0.28, 40) : 0
        let groesse = max(floor(x.code == .qr ? min(r.width / CGFloat(m.b), r.height / CGFloat(m.h)) : r.width / CGFloat(m.b)), 1)
        let bb = groesse * CGFloat(m.b), hh = x.code == .qr ? groesse * CGFloat(m.h) : floor(r.height - zeile)
        if bb > r.width + 1 { hinweis(T("Zu schmal für diesen Code", "Too narrow for this code"), r, c); return }
        var o = CGPoint(x: -bb / 2, y: x.code == .qr ? -hh / 2 : r.minY)
        if viertel {                                   // Ecke auf ganze Druckpunkte legen / snap corner to whole dots
            let f = CGAffineTransform(rotationAngle: x.drehung * .pi / 180), mitte = CGPoint(x: (x.x + x.b / 2) * punkteJeMM, y: (x.y + x.h / 2) * punkteJeMM)
            let p = o.applying(f), ziel = CGPoint(x: (mitte.x + p.x).rounded() - mitte.x, y: (mitte.y + p.y).rounded() - mitte.y)
            o = ziel.applying(f.inverted())
        }
        c.setShouldAntialias(!viertel)
        for y in 0..<m.h { var i = 0
            while i < m.b {                            // zusammenhängende Module in einem Stück / runs in one piece
                guard m.an[y * m.b + i] else { i += 1; continue }
                var j = i; while j < m.b, m.an[y * m.b + j] { j += 1 }
                c.fill(CGRect(x: o.x + CGFloat(i) * groesse, y: o.y + CGFloat(y) * groesse, width: CGFloat(j - i) * groesse, height: x.code == .qr ? groesse : hh)); i = j
            }
        }
        c.setShouldAntialias(true)
        if zeile > 0 {
            var k = x; k.lage = .mitte; k.hoehe = .unten; k.einpassen = true; k.schrift = "Helvetica"; k.fett = false; k.kursiv = false
            text(klar, k, CGRect(x: r.minX, y: r.maxY - zeile + 2, width: r.width, height: zeile - 2), c)
        }
    }

    static func schrift(_ x: Element, _ pt: Double) -> NSFont {
        let m = NSFontManager.shared, g = max(pt, 1) * 300 / 72
        var f = m.font(withFamily: x.schrift, traits: [], weight: 5, size: g) ?? NSFont(name: x.schrift, size: g) ?? .systemFont(ofSize: g)
        if x.fett { f = m.convert(f, toHaveTrait: .boldFontMask) }
        if x.kursiv { f = m.convert(f, toHaveTrait: .italicFontMask) }
        return f
    }

    private static func text(_ t: String, _ x: Element, _ r: CGRect, _ c: CGContext) {
        guard !t.isEmpty else { return }
        let absatz = NSMutableParagraphStyle(); absatz.alignment = x.lage == .links ? .left : x.lage == .mitte ? .center : .right
        func satz(_ pt: Double) -> (NSAttributedString, CGSize) {
            let a = NSAttributedString(string: t, attributes: [.font: schrift(x, pt), .paragraphStyle: absatz, .foregroundColor: NSColor.black])
            return (a, a.boundingRect(with: CGSize(width: x.einpassen ? 1e6 : r.width, height: 1e6), options: [.usesLineFragmentOrigin, .usesFontLeading]).size)
        }
        var pt = x.groesse
        if x.einpassen {                               // größte Schrift, die ohne Umbruch passt / largest size that fits without wrapping
            var u = 1.0, o = 400.0
            for _ in 0..<14 { let m = (u + o) / 2, g = satz(m).1; if g.width <= r.width && g.height <= r.height { u = m } else { o = m } }
            pt = u
        }
        let (a, g) = satz(pt), y = x.hoehe == .oben ? r.minY : x.hoehe == .mitte ? r.midY - g.height / 2 : r.maxY - g.height
        NSGraphicsContext.saveGraphicsState(); defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
        a.draw(with: CGRect(x: r.minX, y: y, width: r.width + (x.einpassen ? 1 : 0), height: g.height + 1), options: [.usesLineFragmentOrigin, .usesFontLeading])
    }

    private static func hinweis(_ t: String, _ r: CGRect, _ c: CGContext) {
        c.setLineWidth(2); c.setLineDash(phase: 0, lengths: [10, 8]); c.stroke(r)
        var k = Element(art: .text); k.einpassen = true; k.lage = .mitte
        text(t, k, r.insetBy(dx: r.width * 0.08, dy: r.height * 0.25), c)
    }

    /// PDF mit einer Seite je Etikett in genau der Größe der Rolle / one page per label, exactly the size of the roll
    static func pdf(_ e: Etikett, _ werte: [Werte]) -> Data {
        let d = NSMutableData(), p: CGFloat = 72 / 300
        var kasten = CGRect(x: 0, y: 0, width: CGFloat(e.r.b) * p, height: CGFloat(e.punkteLang) * p)
        guard let v = CGDataConsumer(data: d), let c = CGContext(consumer: v, mediaBox: &kasten, nil) else { return Data() }
        for w in werte { c.beginPDFPage(nil); c.scaleBy(x: p, y: p); seite(e, w, c); c.endPDFPage() }
        c.closePDF(); return d as Data
    }
    /// Seite in Druckrichtung, Ursprung unten links / page in print direction, origin bottom left
    private static func seite(_ e: Etikett, _ w: Werte, _ c: CGContext) {
        c.translateBy(x: 0, y: CGFloat(e.punkteLang)); c.scaleBy(x: 1, y: -1)
        if e.quer { c.translateBy(x: CGFloat(e.r.b), y: 0); c.rotate(by: .pi / 2) }
        etikett(e, w, c)
    }

    /// Schwarz-weiß wie im Druckfilter gerechnet, so sieht der Druck aus / black and white, same maths as the print filter
    static func vorschau(_ e: Etikett, _ w: Werte) -> CGImage? {
        let b = Int(e.groesse.width), h = Int(e.groesse.height)
        var p = [UInt8](repeating: 255, count: b * h)
        return p.withUnsafeMutableBytes { q -> CGImage? in
            guard let c = CGContext(data: q.baseAddress, width: b, height: h, bitsPerComponent: 8, bytesPerRow: b, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return nil }
            c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: 1, y: -1); etikett(e, w, c)
            let z = q.bindMemory(to: UInt8.self), r = e.druckbar.applying(CGAffineTransform(scaleX: punkteJeMM, y: punkteJeMM))
            var f = [Float](repeating: 0, count: b + 2), g = f
            for y in 0..<h {
                for x in 0..<b {
                    let i = y * b + x
                    if CGFloat(x) < r.minX - 0.5 || CGFloat(x) > r.maxX - 0.5 || CGFloat(y) < r.minY - 0.5 || CGFloat(y) > r.maxY - 0.5 { z[i] = 255; continue }
                    if e.foto {
                        let v = Float(z[i]) + f[x + 1], s: Float = v < 128 ? 0 : 255, d = v - s
                        z[i] = UInt8(s); f[x + 2] += d * 7 / 16; g[x] += d * 3 / 16; g[x + 1] += d * 5 / 16; g[x + 2] += d / 16
                    } else { z[i] = z[i] < 128 ? 0 : 255 }
                }
                f = g; g = [Float](repeating: 0, count: b + 2)
            }
            return c.makeImage()
        }
    }
}

/// Entpackte Bilder, damit beim Ziehen nicht jedes Mal neu gelesen wird / decoded images
enum Bildlager {
    private static let lager = NSCache<NSData, CGImage>()
    static func bild(_ x: Element) -> CGImage? {
        guard let d = x.bild else { return nil }
        if let b = lager.object(forKey: d as NSData) { return b }
        guard let q = CGImageSourceCreateWithData(d as CFData, nil), let b = CGImageSourceCreateImageAtIndex(q, 0, nil) else { return nil }
        lager.setObject(b, forKey: d as NSData); return b
    }
    /// Beliebige Bilddatei (auch PDF, SVG) als PNG, höchstens 1500 Punkte lang, auf Weiß / any image file as PNG on white
    static func aufnehmen(_ n: NSImage) -> (Data, CGSize)? {
        guard n.size.width > 0, n.size.height > 0 else { return nil }
        let px = n.representations.map { CGFloat(max($0.pixelsWide, $0.pixelsHigh)) }.max() ?? 0
        let lang = min(px > 0 ? px : 1500, 1500), f = lang / max(n.size.width, n.size.height), b = max(Int(n.size.width * f), 1), h = max(Int(n.size.height * f), 1)
        guard let c = CGContext(data: nil, width: b, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return nil }
        c.setFillColor(gray: 1, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: b, height: h)); c.interpolationQuality = .high
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        n.draw(in: CGRect(x: 0, y: 0, width: b, height: h)); NSGraphicsContext.restoreGraphicsState()
        guard let i = c.makeImage(), let p = NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:]) else { return nil }
        return (p, CGSize(width: b, height: h))
    }
}
