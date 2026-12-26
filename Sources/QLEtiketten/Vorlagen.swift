import SwiftUI

/// Vorlagen für QR-Codes: Felder ausfüllen statt den Inhalt selbst zu schreiben / QR templates: fill in fields instead of writing the content
enum QRArt: String, Codable, CaseIterable {
    case wlan, link, kontakt, telefon, sms, mail, ort, termin, giro
    var titel: String {
        switch self {
        case .wlan: T("WLAN", "Wi-Fi"); case .link: "Link"; case .kontakt: T("Kontakt", "Contact"); case .telefon: T("Anruf", "Phone call"); case .sms: "SMS"
        case .mail: "E-Mail"; case .ort: T("Ort", "Place"); case .termin: T("Termin", "Event"); case .giro: T("Überweisung (GiroCode)", "SEPA transfer (GiroCode)")
        }
    }
    var bild: String {
        switch self {
        case .wlan: "wifi"; case .link: "link"; case .kontakt: "person.crop.circle"; case .telefon: "phone"; case .sms: "message"
        case .mail: "envelope"; case .ort: "mappin.and.ellipse"; case .termin: "calendar"; case .giro: "eurosign.circle"
        }
    }
    /// Felder in der Reihenfolge der Eingabe / fields in input order
    var felder: [(id: String, titel: String)] {
        switch self {
        case .wlan: [("ssid", T("Netzwerkname", "Network name")), ("kennwort", T("Kennwort", "Password"))]
        case .link: [("url", T("Adresse", "Address"))]
        case .kontakt: [("vorname", T("Vorname", "First name")), ("nachname", T("Nachname", "Last name")), ("firma", T("Firma", "Company")), ("mobil", T("Mobil", "Mobile")), ("telefon", T("Telefon", "Phone")),
                        ("mail", "E-Mail"), ("url", "Website"), ("strasse", T("Straße", "Street")), ("plz", T("PLZ", "Postcode")), ("stadt", T("Stadt", "City")), ("land", T("Land", "Country"))]
        case .telefon: [("telefon", T("Nummer", "Number"))]
        case .sms: [("telefon", T("Nummer", "Number")), ("nachricht", T("Nachricht", "Message"))]
        case .mail: [("mail", T("An", "To")), ("betreff", T("Betreff", "Subject")), ("nachricht", T("Nachricht", "Message"))]
        case .ort: [("ort", T("Name oder Adresse", "Name or address"))]
        case .termin: [("titel", T("Titel", "Title")), ("ort", T("Ort", "Place"))]
        case .giro: [("empfaenger", T("Empfänger", "Recipient")), ("iban", "IBAN"), ("betrag", T("Betrag in €", "Amount in €")), ("zweck", T("Verwendungszweck", "Reference"))]
        }
    }
    var hilfe: String {
        switch self {
        case .wlan: T("iPhone, iPad und Android: Kamera auf den Code halten. Windows 11: Kamera-App, Barcode-Modus. macOS liest WLAN-Codes nicht selbst, dafür Name und Kennwort als Text dazusetzen.", "iPhone, iPad and Android: point the camera at the code. Windows 11: Camera app, barcode mode. macOS does not read Wi-Fi codes itself, so add name and password as text.")
        case .giro: T("Lesen Banking-Apps („Foto-Überweisung“), nicht die Kamera. Betrag und Zweck dürfen leer bleiben.", "Read by banking apps, not by the camera. Amount and reference may be empty.")
        case .ort: T("Öffnet Google Maps.", "Opens Google Maps.")
        case .telefon, .sms: T("Nummer am besten mit Landesvorwahl, z. B. +49 …", "Best with country code, e.g. +49 …")
        default: ""
        }
    }
}

struct QRVorlage: Codable, Equatable {
    var art: QRArt
    var felder: [String: String] = [:]
    subscript(_ k: String) -> String { get { felder[k] ?? "" } set { felder[k] = newValue } }

    static func neu(_ a: QRArt, _ f: [String: String] = [:]) -> QRVorlage {
        var v = QRVorlage(art: a, felder: f); v["art"] = ""
        if a == .termin, v["von"].isEmpty { v["von"] = zeit.string(from: volleStunde); v["bis"] = zeit.string(from: volleStunde.addingTimeInterval(3600)) }
        return v
    }
    static let zeit: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"; return f }()
    static let tag: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd"; return f }()

    /// Inhalt des Codes; leer, solange Pflichtangaben fehlen. Platzhalter zuerst, damit auch Werte aus der Liste maskiert werden.
    /// Code content, empty while required fields are missing. Placeholders first, so list values get escaped as well.
    func inhalt(_ w: Werte?) -> String {
        func roh(_ k: String) -> String { let s = self[k]; return w?.einsetzen(s) ?? s }
        func f(_ k: String) -> String { roh(k).trimmingCharacters(in: .whitespacesAndNewlines) }
        func maske(_ s: String, _ z: String) -> String { s.reduce(into: "") { if z.contains($1) { $0 += "\\" }; $0.append($1) } }
        func v(_ k: String) -> String { maske(f(k), "\\;,").replacingOccurrences(of: "\n", with: "\\n") }
        func nummer(_ k: String) -> String { let s = f(k); return s.contains("{") ? s : s.replacingOccurrences(of: "(0)", with: s.hasPrefix("+") ? "" : "0").filter { "+*#0123456789".contains($0) } }
        func url(_ k: String) -> String { let s = f(k); return s.isEmpty || s.range(of: "^[A-Za-z][A-Za-z0-9+.-]*:", options: .regularExpression) != nil && !s.contains(where: \.isWhitespace) && s.range(of: "^[^/]*:[0-9]", options: .regularExpression) == nil ? s : "https://" + s }
        func prozent(_ s: String) -> String { s.replacingOccurrences(of: "\n", with: "\r\n").addingPercentEncoding(withAllowedCharacters: .init(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~" + (w == nil ? "{}:" : ""))) ?? "" }

        switch art {
        case .wlan:
            let s = roh("ssid"), k = roh("kennwort"), t = self["art"].isEmpty ? "WPA" : self["art"]
            guard !s.isEmpty, t == "nopass" || !k.isEmpty else { return "" }
            return "WIFI:T:\(t);S:\(maske(s, "\\;,:\""));" + (t == "nopass" ? "" : "P:\(maske(k, "\\;,:\""));") + (self["versteckt"] == "1" ? "H:true;" : "") + ";"
        case .link: return url("url")
        case .kontakt:
            let name = [f("vorname"), f("nachname")].filter { !$0.isEmpty }.joined(separator: " ")
            guard !name.isEmpty || !f("firma").isEmpty else { return "" }
            var z = ["BEGIN:VCARD", "VERSION:3.0", "N:\(v("nachname"));\(v("vorname"));;;", "FN:\(maske(name.isEmpty ? f("firma") : name, "\\;,"))"]
            if !f("firma").isEmpty { z.append("ORG:\(v("firma"))") }
            if !nummer("mobil").isEmpty { z.append("TEL;TYPE=CELL:\(nummer("mobil"))") }
            if !nummer("telefon").isEmpty { z.append("TEL;TYPE=WORK,VOICE:\(nummer("telefon"))") }
            if !f("mail").isEmpty { z.append("EMAIL:\(f("mail"))") }
            if !f("url").isEmpty { z.append("URL:\(url("url"))") }
            if ["strasse", "plz", "stadt", "land"].contains(where: { !f($0).isEmpty }) { z.append("ADR;TYPE=WORK:;;\(v("strasse"));\(v("stadt"));;\(v("plz"));\(v("land"))") }
            return (z + ["END:VCARD"]).joined(separator: "\n")
        case .telefon: return nummer("telefon").isEmpty ? "" : "tel:" + nummer("telefon")
        case .sms: return nummer("telefon").isEmpty ? "" : "SMSTO:\(nummer("telefon")):\(f("nachricht"))"
        case .mail:
            guard !f("mail").isEmpty else { return "" }
            let q = [("subject", f("betreff")), ("body", f("nachricht"))].filter { !$0.1.isEmpty }.map { "\($0.0)=\(prozent($0.1))" }.joined(separator: "&")
            return "mailto:\(f("mail"))" + (q.isEmpty ? "" : "?" + q)
        case .ort: return f("ort").isEmpty ? "" : "https://www.google.com/maps/search/?api=1&query=" + prozent(f("ort"))
        case .termin:
            guard !f("titel").isEmpty else { return "" }
            let a = beginn, e = max(ende, a), ganz = self["ganztags"] == "1"
            let bis = ganz ? Calendar.current.date(byAdding: .day, value: 1, to: e) ?? e : e     // Ende zählt bei ganztägig nicht mit / exclusive end
            var z = ["BEGIN:VCALENDAR", "VERSION:2.0", "BEGIN:VEVENT", "SUMMARY:\(v("titel"))"]
            z += ganz ? ["DTSTART;VALUE=DATE:\(Self.tag.string(from: a))", "DTEND;VALUE=DATE:\(Self.tag.string(from: bis))"] : ["DTSTART:\(Self.zeit.string(from: a))", "DTEND:\(Self.zeit.string(from: bis))"]
            if !f("ort").isEmpty { z.append("LOCATION:\(v("ort"))") }
            return (z + ["END:VEVENT", "END:VCALENDAR"]).joined(separator: "\n")
        case .giro:
            let iban = f("iban").filter { !$0.isWhitespace }.uppercased(), name = f("empfaenger")
            if w == nil { return name.isEmpty || iban.isEmpty ? "" : ["BCD", "002", "1", "SCT", "", name, iban, f("betrag").isEmpty ? "" : "EUR" + f("betrag"), "", "", f("zweck")].joined(separator: "\n") }
            guard !name.isEmpty, name.count <= 70, Self.ibanStimmt(iban), f("zweck").count <= 140, let b = Self.betrag(f("betrag")) else { return "" }
            return ["BCD", "002", "1", "SCT", "", name, iban, b, "", "", f("zweck").replacingOccurrences(of: "\n", with: " ")].joined(separator: "\n")
        }
    }
    var beginn: Date { Self.datum(self["von"]) ?? Self.volleStunde }
    var ende: Date { Self.datum(self["bis"]) ?? beginn.addingTimeInterval(3600) }
    private static func datum(_ s: String) -> Date? { s.isEmpty ? nil : zeit.date(from: s) }       // leer ergäbe sonst 1.1.2000 / empty would give 1 Jan 2000
    static var volleStunde: Date { Date(timeIntervalSinceReferenceDate: (Date.now.timeIntervalSinceReferenceDate / 3600).rounded(.up) * 3600) }

    /// Prüfsumme nach ISO 13616 / IBAN checksum
    static func ibanStimmt(_ s: String) -> Bool {
        guard s.range(of: "^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$", options: .regularExpression) != nil, !s.hasPrefix("DE") || s.count == 22 else { return false }
        return (s.dropFirst(4) + s.prefix(4)).reduce(0) { r, c in let w = Int(String(c), radix: 36)!; return (r * (w > 9 ? 100 : 10) + w) % 97 } == 1
    }
    /// „1.234,5“, „1234.50“ → „EUR1234.50“, leer bleibt leer, sonst nil / empty stays empty, nil if invalid
    static func betrag(_ s: String) -> String? {
        var t = s.replacingOccurrences(of: "€", with: "").filter { !$0.isWhitespace }; if t.isEmpty { return "" }
        if t.contains(",") {
            if let k = t.lastIndex(of: ","), let p = t.lastIndex(of: "."), p > k { t = t.replacingOccurrences(of: ",", with: "") }
            else { t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
        } else if t.range(of: "^[0-9]{1,3}(\\.[0-9]{3})+$", options: .regularExpression) != nil { t = t.replacingOccurrences(of: ".", with: "") }
        guard t.range(of: "^[0-9]{1,9}(\\.[0-9]{1,2})?$", options: .regularExpression) != nil else { return nil }
        let teil = t.split(separator: "."), cent = teil.count > 1 ? String(teil[1]).padding(toLength: 2, withPad: "0", startingAt: 0) : "00"
        guard let euro = Int(teil[0]), euro > 0 || cent != "00" else { return nil }
        return "EUR\(euro).\(cent)"
    }

    /// Was noch fehlt oder nicht stimmt / what is missing or wrong
    func mangel(_ w: Werte) -> String? {
        func f(_ k: String) -> String { w.einsetzen(self[k]) }
        switch art {
        case .wlan:
            if f("ssid").isEmpty { return T("Der Netzwerkname fehlt.", "The network name is missing.") }
            if self["art"] == "nopass" { return nil }
            if f("kennwort").isEmpty { return T("Das Kennwort fehlt.", "The password is missing.") }
            if self["art"] != "WEP", !(8...64).contains(f("kennwort").utf8.count) { return T("Ein WPA-Kennwort hat mindestens 8 und höchstens 63 Zeichen.", "A WPA password has 8 to 63 characters.") }
        case .giro:
            if f("empfaenger").isEmpty { return T("Der Empfänger fehlt.", "The recipient is missing.") }
            if f("empfaenger").count > 70 { return T("Der Empfänger darf höchstens 70 Zeichen haben.", "The recipient may have at most 70 characters.") }
            if !Self.ibanStimmt(f("iban").filter { !$0.isWhitespace }.uppercased()) { return T("Die IBAN stimmt nicht.", "The IBAN is not valid.") }
            if Self.betrag(f("betrag")) == nil { return T("Der Betrag stimmt nicht.", "The amount is not valid.") }
            if f("zweck").count > 140 { return T("Der Verwendungszweck darf höchstens 140 Zeichen haben.", "The reference may have at most 140 characters.") }
        case .kontakt: if inhalt(w).isEmpty { return T("Name oder Firma fehlt.", "Name or company is missing.") }
        default: if inhalt(w).isEmpty { return T("„\(art.felder[0].titel)“ fehlt.", "“\(art.felder[0].titel)” is missing.") }
        }
        return nil
    }
    /// Dieselben Angaben zum Lesen / the same details as readable text
    var klartext: String {
        func z(_ t: String, _ k: String) -> String? { self[k].isEmpty ? nil : "\(t): \(self[k])" }
        switch art {
        case .wlan: return [z(T("WLAN", "Wi-Fi"), "ssid"), self["art"] == "nopass" ? nil : z(T("Kennwort", "Password"), "kennwort")].compactMap { $0 }.joined(separator: "\n")
        case .kontakt:
            func w(_ k: [String]) -> String { k.map { self[$0] }.filter { !$0.isEmpty }.joined(separator: " ") }
            return [w(["vorname", "nachname"]), self["firma"], self["mobil"], self["telefon"], self["mail"], self["url"], self["strasse"], w(["plz", "stadt"]), self["land"]].filter { !$0.isEmpty }.joined(separator: "\n")
        case .termin:
            let ganz = self["ganztags"] == "1", b = beginn.formatted(date: .numeric, time: ganz ? .omitted : .shortened)
            return [self["titel"], b, self["ort"]].filter { !$0.isEmpty }.joined(separator: "\n")
        case .giro: return [self["empfaenger"], z("IBAN", "iban"), z(T("Betrag", "Amount"), "betrag").map { $0.contains("€") ? $0 : $0 + " €" }, self["zweck"]].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
        case .mail: return self["mail"]
        case .sms, .telefon: return self["telefon"]
        default: return self[art.felder[0].id]
        }
    }
}

extension Element {
    /// Inhalt eines Codes mit eingesetzten Platzhaltern / code content with placeholders filled in
    func inhalt(_ w: Werte) -> String { code == .qr ? vorlage?.inhalt(w) ?? w.einsetzen(text) : w.einsetzen(text) }
}

/// Eingabefelder der Vorlage / template input fields
struct VorlagenFelder: View {
    @Binding var v: QRVorlage
    let werte: Werte
    var body: some View {
        if v.art == .wlan {
            Picker(T("Sicherheit", "Security"), selection: feld("art", "WPA")) { Text("WPA/WPA2/WPA3").tag("WPA"); Text("WEP").tag("WEP"); Text(T("Ohne Kennwort", "No password")).tag("nopass") }
        }
        ForEach(v.art.felder.filter { !(v.art == .wlan && v["art"] == "nopass" && $0.id == "kennwort") }, id: \.id) { f in
            TextField(f.titel, text: feld(f.id), axis: f.id == "nachricht" ? .vertical : .horizontal).lineLimit(f.id == "nachricht" ? 1...5 : 1...1).autocorrectionDisabled()
        }
        if v.art == .wlan { Toggle(T("Verstecktes Netzwerk", "Hidden network"), isOn: ja("versteckt")) }
        if v.art == .termin {
            let ganz = v["ganztags"] == "1"
            Toggle(T("Ganztägig", "All day"), isOn: ja("ganztags"))
            DatePicker(T("Beginn", "Start"), selection: Binding(get: { v.beginn }, set: { n in let d = v.ende.timeIntervalSince(v.beginn); var k = v; k["von"] = QRVorlage.zeit.string(from: n); k["bis"] = QRVorlage.zeit.string(from: n.addingTimeInterval(max(d, 0))); v = k }), displayedComponents: ganz ? .date : [.date, .hourAndMinute])
            DatePicker(T("Ende", "End"), selection: Binding(get: { max(v.ende, v.beginn) }, set: { v["bis"] = QRVorlage.zeit.string(from: $0) }), in: v.beginn..., displayedComponents: ganz ? .date : [.date, .hourAndMinute])
        }
        if let m = v.mangel(werte) { Label(m, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange) }
        if !v.art.hilfe.isEmpty { Text(v.art.hilfe).font(.callout).foregroundStyle(.secondary) }
    }
    private func feld(_ k: String, _ leer: String = "") -> Binding<String> { Binding(get: { v[k].isEmpty ? leer : v[k] }, set: { v[k] = $0 }) }
    private func ja(_ k: String) -> Binding<Bool> { Binding(get: { v[k] == "1" }, set: { v[k] = $0 ? "1" : "" }) }
}
