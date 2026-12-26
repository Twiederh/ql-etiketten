import SwiftUI

struct Eigenschaften: View {
    @Binding var e: Etikett
    @Binding var auswahl: Set<UUID>
    @Binding var zeile: Int
    let bildWaehlen: () -> Void, csvWaehlen: () -> Void
    private static let schriften = NSFontManager.shared.availableFontFamilies.filter { !$0.hasPrefix(".") }

    var body: some View {
        Form {
            if auswahl.count == 1, let i = e.elemente.firstIndex(where: { auswahl.contains($0.id) }) { objekt(element(e.elemente[i].id, e.elemente[i])) }
            else { etikett; liste }
        }.formStyle(.grouped)
    }
    /// Über die Kennung statt über den Platz, sonst stürzt ein Feld beim Löschen ab / by id, not by index
    private func element(_ id: UUID, _ alt: Element) -> Binding<Element> {
        Binding(get: { e.elemente.first { $0.id == id } ?? alt }, set: { n in if let i = e.elemente.firstIndex(where: { $0.id == id }) { e.elemente[i] = n } })
    }

    @ViewBuilder private var etikett: some View {
        Section(T("Etikett", "Label")) {
            Picker(T("Rolle", "Roll"), selection: Binding(get: { e.rolle }, set: { n in var k = e; k.rolle = n; k.quer = k.r.endlos || k.r.mmL > k.r.mmB; e = k })) {
                Section(T("Einzeletiketten", "Die-cut")) { ForEach(Rolle.alle.filter { !$0.endlos }) { Text($0.titel).tag($0.id) } }
                Section(T("Endlosband", "Continuous")) { ForEach(Rolle.alle.filter(\.endlos)) { Text($0.titel).tag($0.id) } }
            }
            if e.r.endlos {
                Toggle(T("Länge nach Inhalt", "Length fits content"), isOn: $e.laengeAuto)
                if !e.laengeAuto { zahl(T("Länge", "Length"), $e.laenge, "mm", 25.4...999) }
            }
            Picker(T("Ausrichtung", "Orientation"), selection: $e.quer) { Text(T("Längs zum Band", "Along the tape")).tag(true); Text(T("Quer zum Band", "Across the tape")).tag(false) }
            Picker(T("Druckart", "Print mode"), selection: $e.foto) { Text(T("Text und Codes", "Text and codes")).tag(false); Text(T("Foto", "Photo")).tag(true) }
        }
        if !e.elemente.isEmpty { Section(T("Objekte", "Objects")) { ForEach(e.elemente.reversed()) { x in Button { auswahl = [x.id] } label: { Text(x.titel).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(.plain) } } }
    }
    private var liste: some View {
        Section {
            if e.serie.zeilen.isEmpty { Button(T("Liste laden (CSV) …", "Load list (CSV) …"), action: csvWaehlen) }
            else {
                LabeledContent(T("Zeilen", "Rows"), value: String(e.serie.zeilen.count))
                Text(e.serie.spalten.map { "{\($0)}" }.joined(separator: "  ")).font(.callout).textSelection(.enabled)
                HStack { Button(T("Andere …", "Replace …"), action: csvWaehlen); Button(T("Entfernen", "Remove")) { e.serie = Serie(); zeile = 0 } }
            }
        } header: { Text(T("Serie", "Series")) } footer: {
            Text(T("In Texten und Codes: {Spalte} aus der Liste, {nr} oder {nr:4} zählt hoch, {datum}, {zeit}.", "In text and codes: {Column} from the list, {no} or {no:4} counts up, {date}, {time}.")).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private func objekt(_ b: Binding<Element>) -> some View {
        let x = b.wrappedValue
        switch x.art {
        case .text:
            Section("Text") {
                TextEditor(text: b.text).font(.body).frame(minHeight: 60).accessibilityLabel("Text")
                platzhalter(b)
                Picker(T("Schrift", "Font"), selection: b.schrift) { ForEach(Self.schriften, id: \.self) { Text($0) } }
                Toggle(T("Größe an Rahmen anpassen", "Fit size to frame"), isOn: b.einpassen)
                if !x.einpassen { zahl(T("Größe", "Size"), b.groesse, "pt", 4...400) }
                HStack { Toggle(T("Fett", "Bold"), isOn: b.fett); Toggle(T("Kursiv", "Italic"), isOn: b.kursiv) }.toggleStyle(.button)
                Picker(T("Ausrichtung", "Alignment"), selection: b.lage) {
                    Image(systemName: "text.alignleft").tag(Lage.links).accessibilityLabel(T("Links", "Left")); Image(systemName: "text.aligncenter").tag(Lage.mitte).accessibilityLabel(T("Mitte", "Centre"))
                    Image(systemName: "text.alignright").tag(Lage.rechts).accessibilityLabel(T("Rechts", "Right")) }.pickerStyle(.segmented)
                Picker(T("Senkrecht", "Vertical"), selection: b.hoehe) { Text(T("Oben", "Top")).tag(Hoehe.oben); Text(T("Mitte", "Middle")).tag(Hoehe.mitte); Text(T("Unten", "Bottom")).tag(Hoehe.unten) }.pickerStyle(.segmented)
            }
        case .code:
            Section("Code") {
                Picker(T("Art", "Type"), selection: b.code) { ForEach(CodeArt.allCases, id: \.self) { Text($0.titel).tag($0) } }
                TextField(T("Inhalt", "Content"), text: b.text, axis: .vertical).lineLimit(1...5)
                platzhalter(b)
                if x.code != .qr { Toggle(T("Klartext darunter", "Text below"), isOn: b.klartext) }
            }
        case .bild:
            Section(T("Bild", "Image")) {
                Button(T("Bild wählen …", "Choose image …"), action: bildWaehlen)
                Picker(T("Druckart", "Print mode"), selection: $e.foto) { Text(T("Text und Codes", "Text and codes")).tag(false); Text(T("Foto", "Photo")).tag(true) }
            }
        case .rechteck, .ellipse, .linie:
            Section(x.titel) {
                if x.art != .linie { Toggle(T("Gefüllt", "Filled"), isOn: b.gefuellt) }
                if !x.gefuellt || x.art == .linie { zahl(T("Strichstärke", "Line width"), b.strich, "mm", 0.1...20) }
                if x.art == .rechteck { zahl(T("Eckenradius", "Corner radius"), b.radius, "mm", 0...50) }
            }
        }
        Section(T("Lage", "Position")) {
            zahl(T("Von links", "From left"), b.x, "mm", -500...1000); zahl(T("Von oben", "From top"), b.y, "mm", -500...1000)
            zahl(T("Breite", "Width"), b.b, "mm", 1...1000); zahl(T("Höhe", "Height"), b.h, "mm", 1...1000)
            zahl(T("Drehung", "Rotation"), b.drehung, "°", -360...360)
            HStack {
                Button(T("Um 90° drehen", "Rotate 90°")) { b.wrappedValue.drehung = (x.drehung + 90).truncatingRemainder(dividingBy: 360) }
                Button(T("Löschen", "Delete"), role: .destructive) { e.elemente.removeAll { $0.id == x.id }; auswahl = [] }
            }
        }
    }
    private func platzhalter(_ b: Binding<Element>) -> some View {
        Menu(T("Platzhalter einfügen", "Insert placeholder")) {
            ForEach(e.serie.spalten, id: \.self) { s in Button(s) { b.wrappedValue.text += "{\(s)}" } }
            if !e.serie.spalten.isEmpty { Divider() }
            Button(T("Laufende Nummer", "Running number")) { b.wrappedValue.text += T("{nr}", "{no}") }
            Button(T("Datum", "Date")) { b.wrappedValue.text += T("{datum}", "{date}") }
            Button(T("Uhrzeit", "Time")) { b.wrappedValue.text += T("{zeit}", "{time}") }
        }
    }
    private func zahl(_ t: String, _ b: Binding<Double>, _ einheit: String, _ grenzen: ClosedRange<Double>) -> some View {
        LabeledContent(t) { HStack(spacing: 4) {
            TextField(t, value: Binding(get: { b.wrappedValue }, set: { b.wrappedValue = min(max($0, grenzen.lowerBound), grenzen.upperBound) }), format: .number.precision(.fractionLength(0...2)).grouping(.never))
                .labelsHidden().multilineTextAlignment(.trailing).frame(width: 64)
            Text(einheit).foregroundStyle(.secondary).frame(width: 24, alignment: .leading)
        } }
    }
}
