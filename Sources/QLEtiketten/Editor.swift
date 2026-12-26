import SwiftUI
import UniformTypeIdentifiers

struct Editor: View {
    @Binding var e: Etikett
    let name: String
    @State private var auswahl: Set<UUID> = []
    @State private var entwurf: Etikett?                 // während des Ziehens, damit es ein Schritt zum Widerrufen bleibt / while dragging, one undo step
    @State private var griff = Griff.keiner
    @State private var linien: (x: CGFloat?, y: CGFloat?) = (nil, nil)
    @State private var zoom = 1.0
    @State private var zeile = 0
    @State private var druckt = false
    @State private var zeigtLeiste = true
    @State private var waehlt: Wahl?
    @State private var zeigtWahl = false
    @State private var fehler = ""
    @FocusState private var fokus: Bool

    enum Griff: Equatable { case keiner, offen, bewegen, ecke(Int) }
    enum Wahl { case bild, csv }
    private var sicht: Etikett { entwurf ?? e }
    private var werte: Werte { e.serie.zeilen.isEmpty ? Werte() : Werte(felder: e.serie.werte(min(zeile, e.serie.zeilen.count - 1)), nr: zeile + 1) }

    var body: some View {
        GeometryReader { g in
            let m = sicht.mm, s = min((g.size.width - 80) / m.width, (g.size.height - 80) / m.height, 14) * zoom
            ScrollView([.horizontal, .vertical]) {
                flaeche(max(s, 0.5)).frame(minWidth: g.size.width, minHeight: g.size.height)
            }.background(Color(nsColor: .underPageBackgroundColor))
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { fuss }
        .toolbar { leiste }
        .inspector(isPresented: $zeigtLeiste) { Eigenschaften(e: $e, auswahl: $auswahl, zeile: $zeile, werte: werte, bildWaehlen: { waehlen(.bild) }, csvWaehlen: { waehlen(.csv) }).inspectorColumnWidth(min: 270, ideal: 300, max: 400) }
        .sheet(isPresented: $druckt) { Druckfenster(e: $e, name: name) }
        .fileImporter(isPresented: $zeigtWahl, allowedContentTypes: waehlt == .csv ? [.commaSeparatedText, .tabSeparatedText, .plainText] : [.image, .pdf]) { r in
            if case .success(let u) = r { waehlt == .csv ? csv(u) : bild(u) }
        }
        .alert(T("Das hat nicht geklappt", "Something went wrong"), isPresented: .init(get: { !fehler.isEmpty }, set: { if !$0 { fehler = "" } })) { } message: { Text(fehler) }
        .focusedSceneValue(\.aktionen, Aktionen(drucken: { druckt = true }, verdoppeln: verdoppeln, vorn: { ordnen(true) }, hinten: { ordnen(false) }, auswahl: !auswahl.isEmpty))
        .onAppear { fokus = true }
    }

    // MARK: Zeichenfläche / canvas
    private func flaeche(_ s: CGFloat) -> some View {
        let v = sicht, m = v.mm, d = v.druckbar, form = v.r.rund ? AnyShape(Ellipse()) : AnyShape(RoundedRectangle(cornerRadius: v.r.endlos ? 0 : 2 * s))
        return ZStack(alignment: .topLeading) {
            form.fill(.white).shadow(color: .black.opacity(0.25), radius: 5, y: 2)
            Canvas { c, _ in c.withCGContext { k in k.scaleBy(x: s / punkteJeMM, y: s / punkteJeMM); Zeichner.etikett(v, werte, k) } }.clipShape(form)
            (v.r.rund ? AnyShape(Ellipse()) : AnyShape(Rectangle())).stroke(Color.accentColor.opacity(0.35), style: .init(lineWidth: 1, dash: [4, 4]))
                .frame(width: d.width * s, height: d.height * s).offset(x: d.minX * s, y: d.minY * s)
            if let x = linien.x { Rectangle().fill(.pink).frame(width: 1, height: m.height * s).offset(x: x * s) }
            if let y = linien.y { Rectangle().fill(.pink).frame(width: m.width * s, height: 1).offset(y: y * s) }
            ForEach(v.elemente.filter { auswahl.contains($0.id) }) { x in rahmen(x, s) }
        }
        .frame(width: m.width * s, height: m.height * s)
        .contentShape(Rectangle().inset(by: -20))
        .gesture(ziehen(s))
        .focusable().focusEffectDisabled().focused($fokus)
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow], phases: [.down, .repeat]) { k in
            guard !auswahl.isEmpty else { return .ignored }
            let w = k.modifiers.contains(.shift) ? 5.0 : 0.5
            aendern { $0.x += k.key == .leftArrow ? -w : k.key == .rightArrow ? w : 0; $0.y += k.key == .upArrow ? -w : k.key == .downArrow ? w : 0 }
            return .handled
        }
        .onKeyPress(.escape) { auswahl = []; return .handled }
        .onDeleteCommand { loeschen() }
        .onCopyCommand { kopieren() }
        .onCutCommand { let k = kopieren(); loeschen(); return k }
        .onPasteCommand(of: [.etikettObjekte, .image, .fileURL, .utf8PlainText]) { einfuegen($0) }
        .dropDestination(for: URL.self) { u, _ in u.forEach(bild); return !u.isEmpty }
        .accessibilityLabel(T("Etikett", "Label"))
        .padding(40)
    }

    private func rahmen(_ x: Element, _ s: CGFloat) -> some View {
        ZStack {
            Rectangle().stroke(Color.accentColor, lineWidth: 1.5)
            if auswahl.count == 1 { ForEach(0..<8, id: \.self) { i in
                let p = Self.ecken[i]
                Rectangle().fill(.white).stroke(Color.accentColor, lineWidth: 1).frame(width: 8, height: 8).position(x: p.x * x.b * s, y: p.y * x.h * s)
            } }
        }
        .frame(width: x.b * s, height: x.h * s).rotationEffect(.degrees(x.drehung)).offset(x: x.x * s, y: x.y * s).allowsHitTesting(false)
    }
    private static let ecken: [CGPoint] = [(0, 0), (0.5, 0), (1, 0), (1, 0.5), (1, 1), (0.5, 1), (0, 1), (0, 0.5)].map { CGPoint(x: $0.0, y: $0.1) }

    /// Punkt in das ungedrehte Rechteck des Objekts umrechnen / point in the object's unrotated frame
    private func innen(_ p: CGPoint, _ x: Element) -> CGPoint {
        let m = CGPoint(x: x.rahmen.midX, y: x.rahmen.midY)
        return p.applying(CGAffineTransform(translationX: m.x, y: m.y).rotated(by: -x.drehung * .pi / 180).translatedBy(x: -m.x, y: -m.y))
    }

    private func ziehen(_ s: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                if griff == .keiner { beginnen(CGPoint(x: g.startLocation.x / s, y: g.startLocation.y / s), s) }
                guard hypot(g.translation.width, g.translation.height) > 3 || entwurf != nil else { return }
                let t = CGSize(width: g.translation.width / s, height: g.translation.height / s)
                switch griff { case .bewegen: bewegen(t, 5 / s); case .ecke(let i): ziehen(i, t); default: break }
            }
            .onEnded { _ in if let n = entwurf, n != e { e = n }; entwurf = nil; griff = .keiner; linien = (nil, nil) }
    }
    private func beginnen(_ p: CGPoint, _ s: CGFloat) {
        fokus = true
        let dazu = NSEvent.modifierFlags.contains(.shift)
        if auswahl.count == 1, !dazu, let x = e.elemente.first(where: { auswahl.contains($0.id) }) {
            let q = innen(p, x), nah = Self.ecken.indices.map { i in (i, hypot(x.x + Self.ecken[i].x * x.b - q.x, x.y + Self.ecken[i].y * x.h - q.y)) }.min { $0.1 < $1.1 }!
            if nah.1 < 8 / s { griff = .ecke(nah.0); return }
        }
        guard let x = e.elemente.last(where: { $0.rahmen.insetBy(dx: min(0, ($0.b * s - 12) / 2 / s), dy: min(0, ($0.h * s - 12) / 2 / s)).contains(innen(p, $0)) }) else { if !dazu { auswahl = [] }; griff = .offen; return }
        if dazu { if auswahl.contains(x.id) { auswahl.remove(x.id); griff = .offen; return }; auswahl.insert(x.id) } else if !auswahl.contains(x.id) { auswahl = [x.id] }
        griff = .bewegen
    }
    private func bewegen(_ t: CGSize, _ nah: CGFloat) {
        var n = e; let i = n.elemente.indices.filter { auswahl.contains(n.elemente[$0].id) }
        guard let erst = i.first else { return }
        let start = i.dropFirst().reduce(n.elemente[erst].huelle) { $0.union(n.elemente[$1].huelle) }.offsetBy(dx: t.width, dy: t.height)
        var dx = t.width, dy = t.height; linien = (nil, nil)
        if !NSEvent.modifierFlags.contains(.command) {     // ⌘ schaltet das Einrasten aus / ⌘ disables snapping
            let andere = n.elemente.filter { !auswahl.contains($0.id) }.map(\.huelle), d = n.druckbar, m = n.mm
            if let (a, z) = raster([start.minX, start.midX, start.maxX], [m.width / 2, d.minX, d.maxX] + andere.flatMap { [$0.minX, $0.midX, $0.maxX] }, nah) { dx += a; linien.x = z }
            if let (a, z) = raster([start.minY, start.midY, start.maxY], [m.height / 2, d.minY, d.maxY] + andere.flatMap { [$0.minY, $0.midY, $0.maxY] }, nah) { dy += a; linien.y = z }
        }
        for k in i { n.elemente[k].x = runden(n.elemente[k].x + dx); n.elemente[k].y = runden(n.elemente[k].y + dy) }
        entwurf = n
    }
    private func raster(_ von: [CGFloat], _ ziele: [CGFloat], _ nah: CGFloat) -> (CGFloat, CGFloat)? {
        von.flatMap { v in ziele.map { ($0 - v, $0) } }.filter { abs($0.0) < nah }.min { abs($0.0) < abs($1.0) }
    }
    private func ziehen(_ i: Int, _ t: CGSize) {
        guard let k = e.elemente.firstIndex(where: { auswahl.contains($0.id) }) else { return }
        var n = e, x = n.elemente[k]; let p = Self.ecken[i], w = x.drehung * .pi / 180, alt = x
        let dx = t.width * cos(w) + t.height * sin(w), dy = -t.width * sin(w) + t.height * cos(w)
        x.b = max(x.b + (p.x - 0.5) * 2 * dx, 1); x.h = max(x.h + (p.y - 0.5) * 2 * dy, 1)
        let ecke = p.x != 0.5 && p.y != 0.5
        if ecke, x.art == .bild || (x.art == .code && x.code == .qr) || NSEvent.modifierFlags.contains(.shift) { let f = max(x.b / alt.b, x.h / alt.h); x.b = alt.b * f; x.h = alt.h * f }
        x.b = runden(x.b); x.h = runden(x.h)
        // Die gegenüberliegende Ecke bleibt liegen, auch gedreht / the opposite corner stays in place
        let mx = (p.x - 0.5) * (x.b - alt.b), my = (p.y - 0.5) * (x.h - alt.h)
        x.x = alt.x + alt.b / 2 + mx * cos(w) - my * sin(w) - x.b / 2; x.y = alt.y + alt.h / 2 + mx * sin(w) + my * cos(w) - x.h / 2
        n.elemente[k] = x; entwurf = n
    }
    private func runden(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    // MARK: Leisten / toolbar
    @ToolbarContentBuilder private var leiste: some ToolbarContent {
        ToolbarItemGroup {
            knopf("Text", "textformat") { neu(Element(art: .text, b: 40, h: 8, text: "Text")) }
            Menu {
                Button("QR-Code") { code(.qr) }
                Section(T("QR-Code mit Vorlage", "QR code from template")) { ForEach(QRArt.allCases, id: \.self) { a in Button { code(.qr, a) } label: { Label(a.titel, systemImage: a.bild) } } }
                Section(T("Strichcode", "Barcode")) { ForEach(CodeArt.allCases.filter { $0 != .qr }, id: \.self) { a in Button(a.titel) { code(a) } } }
            } label: { Label(T("Code", "Code"), systemImage: "qrcode") }
            knopf(T("Bild", "Image"), "photo") { waehlen(.bild, neu: true) }
            Menu {
                Button(T("Linie", "Line")) { neu(Element(art: .linie, b: 40, h: 2)) }
                Button(T("Rechteck", "Rectangle")) { neu(Element(art: .rechteck, b: 30, h: 12)) }
                Button("Ellipse") { neu(Element(art: .ellipse, b: 15, h: 15)) }
            } label: { Label(T("Form", "Shape"), systemImage: "square.on.circle") }
        }
        ToolbarItem { knopf(T("Drucken", "Print"), "printer") { druckt = true } }
        ToolbarItem { knopf(T("Eigenschaften", "Inspector"), "sidebar.trailing") { zeigtLeiste.toggle() } }
    }
    private func knopf(_ t: String, _ b: String, _ f: @escaping () -> Void) -> some View { Button(action: f) { Label(t, systemImage: b) }.help(t) }
    private var fuss: some View {
        HStack(spacing: 12) {
            Text(e.r.titel); Text(String(format: "%.0f × %.0f mm", sicht.mm.width, sicht.mm.height)).foregroundStyle(.secondary)
            Spacer()
            if !e.serie.zeilen.isEmpty { Stepper(T("Zeile \(zeile + 1) von \(e.serie.zeilen.count)", "Row \(zeile + 1) of \(e.serie.zeilen.count)"), value: $zeile, in: 0...(e.serie.zeilen.count - 1)) }
            Slider(value: $zoom, in: 0.5...5) { Text("Zoom") }.labelsHidden().frame(width: 120); Text("\(Int(zoom * 100)) %").monospacedDigit().frame(width: 48, alignment: .trailing)
        }.font(.callout).padding(.horizontal, 14).padding(.vertical, 6).background(.bar)
    }

    // MARK: Ändern / editing
    private func aendern(_ f: (inout Element) -> Void) { var n = e; for i in n.elemente.indices where auswahl.contains(n.elemente[i].id) { f(&n.elemente[i]) }; e = n }
    private func loeschen() { e.elemente.removeAll { auswahl.contains($0.id) }; auswahl = [] }
    private func ordnen(_ vorn: Bool) { let a = e.elemente.filter { auswahl.contains($0.id) }, r = e.elemente.filter { !auswahl.contains($0.id) }; e.elemente = vorn ? r + a : a + r }
    private func verdoppeln() { aufnehmen(e.elemente.filter { auswahl.contains($0.id) }) }
    private func aufnehmen(_ x: [Element]) {
        let n = x.map { var k = $0; k.id = UUID(); k.x += 2; k.y += 2; return k }; guard !n.isEmpty else { return }
        e.elemente += n; auswahl = Set(n.map(\.id))
    }
    /// Neues Objekt in die Mitte, passend verkleinert / new object, centred and scaled to fit
    private func neu(_ x: Element) {
        var x = x; let d = e.druckbar, f = min(1, d.width / x.b, d.height / x.h)
        if x.art == .bild || x.art == .code { x.b *= f; x.h *= f } else { x.b = min(x.b, d.width); x.h = min(x.h, d.height) }
        x.x = runden(d.midX - x.b / 2); x.y = runden(d.midY - x.h / 2); e.elemente.append(x); auswahl = [x.id]
    }
    private func code(_ a: CodeArt, _ v: QRArt? = nil) {
        let g = v == .kontakt || v == .termin || v == .giro ? 28.0 : 20         // viel Inhalt braucht mehr Platz / more content needs more room
        var x = Element(art: .code, b: a == .qr ? g : 45, h: a == .qr ? g : 15, code: a, vorlage: v.map { QRVorlage.neu($0) })
        x.text = a == .qr ? "https://" : a == .ean13 ? "400638133393" : "12345678"; neu(x)
    }
    private func waehlen(_ w: Wahl, neu: Bool = false) { if neu { auswahl = [] }; waehlt = w; zeigtWahl = true }
    private func bild(_ u: URL) {
        let z = u.startAccessingSecurityScopedResource(); defer { if z { u.stopAccessingSecurityScopedResource() } }
        guard let n = NSImage(contentsOf: u) else { fehler = T("Diese Datei ist kein Bild.", "This file is not an image."); return }
        bild(n)
    }
    private func bild(_ n: NSImage) {
        guard let (d, g) = Bildlager.aufnehmen(n) else { return }
        if auswahl.count == 1, let i = e.elemente.firstIndex(where: { auswahl.contains($0.id) && $0.art == .bild }) { e.elemente[i].bild = d; return }
        let f = 30 / max(g.width, g.height); neu(Element(art: .bild, b: g.width * f, h: g.height * f, bild: d))
    }
    private func csv(_ u: URL) {
        let z = u.startAccessingSecurityScopedResource(); defer { if z { u.stopAccessingSecurityScopedResource() } }
        guard let d = try? Data(contentsOf: u), let s = Serie.lesen(d) else { fehler = T("Die Liste braucht eine Kopfzeile und mindestens eine Zeile.", "The list needs a header row and at least one row."); return }
        e.serie = s; zeile = 0
    }
    private func kopieren() -> [NSItemProvider] {
        let x = e.elemente.filter { auswahl.contains($0.id) }; guard !x.isEmpty, let d = try? JSONEncoder().encode(x) else { return [] }
        return [NSItemProvider(item: d as NSData, typeIdentifier: UTType.etikettObjekte.identifier)]
    }
    private func einfuegen(_ p: [NSItemProvider]) {
        for i in p {
            if i.hasItemConformingToTypeIdentifier(UTType.etikettObjekte.identifier) {
                i.loadDataRepresentation(forTypeIdentifier: UTType.etikettObjekte.identifier) { d, _ in if let d, let x = try? JSONDecoder().decode([Element].self, from: d) { Task { @MainActor in aufnehmen(x) } } }
            } else if i.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                _ = i.loadObject(ofClass: URL.self) { u, _ in if let u { Task { @MainActor in bild(u) } } }
            } else if i.canLoadObject(ofClass: NSImage.self) {
                i.loadObject(ofClass: NSImage.self) { n, _ in if let n = n as? NSImage { Task { @MainActor in auswahl = []; bild(n) } } }
            } else { _ = i.loadObject(ofClass: String.self) { t, _ in if let t { Task { @MainActor in neu(Element(art: .text, b: 60, h: 15, text: t)) } } } }
        }
    }
}
extension UTType { static let etikettObjekte = UTType(exportedAs: "io.github.twiederh.ql-etikett-objekte", conformingTo: .data) }
