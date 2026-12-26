# QL-Etiketten

*[English](README.en.md)*

Druckertreiber und Etiketten-Editor für den Brother QL-500 am Mac (Apple-Chip, ab macOS 14). Brothers eigener Treiber ist reiner Intel-Code und braucht Rosetta, dieser nicht.

## Bauen und einrichten

```bash
INSTALL=1 ./bauen.command
```

`WEITERGABE=1 ./bauen.command` lässt die App von Apple beglaubigen und erstellt ein DMG für andere Macs, eigene Werte dafür stehen in `Lokal.sh` (Vorlage `Lokal.sh.example`).

Dann in der App unter **QL-Etiketten → Einstellungen** auf **Einrichten** klicken (oder beim ersten Drucken). macOS fragt nach einem Administrator. Der neue Drucker heißt „Brother QL-500 (QL-Etiketten)“ und steht auch in allen anderen Programmen zur Auswahl. Ein vorhandener Drucker mit Brothers Treiber bleibt unverändert.

## Editor

- Text (auch passend zum Rahmen), QR-Code, Code 128, EAN-13, Bilder, Linien, Rechtecke, Ellipsen
- Vorlagen für QR-Codes: WLAN, Link, Kontakt, Anruf, SMS, E-Mail, Ort, Termin, Überweisung (GiroCode). Platzhalter gehen in jedem Feld, „Angaben als Text dazusetzen“ druckt sie auch lesbar. Das WLAN-Kennwort steht im Klartext in der gespeicherten Datei.
- Ziehen mit Einrasten (⌘ schaltet es aus), Pfeiltasten 0,5 mm, mit Umschalttaste 5 mm; Umschalttaste + Klick wählt mehrere aus
- Alle 18 Rollen des QL-500, Endlosband mit fester Länge oder Länge nach Inhalt
- Serien: CSV mit Kopfzeile laden und `{Spalte}` in Texte und Codes schreiben; dazu `{nr}`, `{nr:4}`, `{datum}`, `{zeit}`
- Die Vorschau im Druckfenster ist schwarz-weiß gerechnet wie der Druck. „Text und Codes“ druckt scharf, „Foto“ mit Halbtönen.

Ohne Fenster: `QL-Etiketten.app/Contents/MacOS/QLEtiketten --pdf datei.etikett ziel.pdf` (oder `--png`).

## Treiber

`treiber/rastertoql500.c` ist der Druckfilter, `treiber/ppd.py` erzeugt die Druckerbeschreibung `QL-500.ppd`. Die Maße der Rollen stehen dreimal: in `ppd.py`, im Filter und in `Sources/QLEtiketten/Modell.swift`. Die Ausgabe ist für alle 18 Rollen byteweise mit der von Brothers Filter verglichen.

Der QL-500 hat kein automatisches Messer, geschnitten wird mit der Taste am Gerät.

## Brothers Software entfernen

In der App unter **Einstellungen → Brother-Software → Entfernen …** oder mit `brother-entfernen.command` (Doppelklick). Es entfernt Brothers Drucker, Treiber, den P-touch Editor und die P-touch Update Software samt Einstellungen. Es zeigt erst alles an, fragt nach und schiebt es in den Papierkorb. Ungesicherte Etiketten aus dem P-touch Editor kopiert es vorher nach „Dokumente/P-touch gerettet“. QL-Etiketten und eigene `.lbx`-Dateien bleiben. Gibt es einen anderen Brother-Drucker als QL oder PT, entfernt es nichts. Nur anzeigen: `./brother-entfernen.command --zeigen`

## Lizenz

MIT, siehe [LICENSE](LICENSE). Kein Produkt von Brother; Brother ist eine Marke der Brother Industries, Ltd.
