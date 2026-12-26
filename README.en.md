# QL-Etiketten

*[Deutsch](README.md)*

Printer driver and label editor for the Brother QL-500 on the Mac (Apple silicon, macOS 14 or later). Brother’s own driver is Intel-only and needs Rosetta, this one does not.

## Build and set up

```bash
INSTALL=1 ./bauen.command
```

`WEITERGABE=1 ./bauen.command` has the app notarised by Apple and creates a DMG for other Macs; your own values go in `Lokal.sh` (template `Lokal.sh.example`).

Then click **Set up** in **QL-Etiketten → Settings** (or when you first print). macOS asks for an administrator. The new printer is called “Brother QL-500 (QL-Etiketten)” and is available in all other apps too. An existing printer using Brother’s driver stays untouched.

## Editor

- Text (can fit its frame), QR code, Code 128, EAN-13, images, lines, rectangles, ellipses
- QR code templates: Wi-Fi, link, contact, phone call, SMS, email, place, event, SEPA transfer (GiroCode). Placeholders work in every field, “Add details as text” also prints them readable. The Wi-Fi password is stored in plain text in the saved file.
- Dragging with snapping (⌘ turns it off), arrow keys move 0.5 mm, 5 mm with Shift; Shift-click selects several
- All 18 QL-500 rolls, continuous tape with a fixed length or a length that fits the content
- Series: load a CSV with a header row and write `{Column}` in text and codes; also `{no}`, `{no:4}`, `{date}`, `{time}`
- The preview in the print window is computed in black and white like the print. “Text and codes” prints sharp, “Photo” uses halftones.

Without a window: `QL-Etiketten.app/Contents/MacOS/QLEtiketten --pdf file.etikett target.pdf` (or `--png`).

## Driver

`treiber/rastertoql500.c` is the print filter, `treiber/ppd.py` generates the printer description `QL-500.ppd`. The roll sizes exist three times: in `ppd.py`, in the filter and in `Sources/QLEtiketten/Modell.swift`. The output was compared byte by byte with Brother’s filter for all 18 rolls.

The QL-500 has no automatic cutter, use the button on the device.

## Removing Brother’s software

In the app under **Settings → Brother software → Remove …**, or with `brother-entfernen.command` (double-click). It removes Brother’s printers, driver, P-touch Editor and P-touch Update Software including their settings. It lists everything first, asks, then moves it to the Trash. Unsaved labels from P-touch Editor are copied to “Documents/P-touch gerettet” first. QL-Etiketten and your own `.lbx` files stay. If there is a Brother printer other than QL or PT, it removes nothing. List only: `./brother-entfernen.command --zeigen`

## License

MIT, see [LICENSE](LICENSE). Not a Brother product; Brother is a trademark of Brother Industries, Ltd.
