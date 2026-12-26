#!/bin/zsh
# Entfernt Brothers Software für die Etikettendrucker QL und PT: Drucker, Treiber, P-touch Editor, P-touch Update Software, Einstellungen.
# Zeigt erst alles an, fragt nach und schiebt es in den Papierkorb. QL-Etiketten und eigene .lbx-Dateien bleiben.
#   Doppelklick oder ./brother-entfernen.command     anzeigen und nachfragen
#   ./brother-entfernen.command --zeigen             nur anzeigen
# Removes Brother’s software for QL and PT label printers: printers, driver, P-touch Editor, P-touch Update Software, settings.
# Lists everything first, asks, then moves it to the Trash. QL-Etiketten and your own .lbx files stay. --zeigen only lists.
setopt null_glob no_nomatch
W=${BROTHER_TEST:-}                       # nur zum Testen: nachgebauter Ordnerbaum, ohne Drucker und root / for tests only
N=${SUDO_USER:-$USER}
if [[ -n "$W" ]]; then H=$W/Users/test; else H=$(dscl . -read "/Users/$N" NFSHomeDirectory | sed 's/^NFSHomeDirectory: *//'); fi
[[ -n "$H" && -d "$H" && "$N" != root ]] || { echo "Bitte als normaler Benutzer starten. / Please start as a normal user."; exit 1; }
if (( EUID == 0 )); then S=$(sudo -u "$N" defaults read -g AppleLanguages 2>/dev/null | sed -n 2p); else S=$(defaults read -g AppleLanguages 2>/dev/null | sed -n 2p); fi
[[ -n "$BROTHER_SPRACHE" ]] && S=$BROTHER_SPRACHE
T() { if [[ "${S//[\" ]/}" == de* ]]; then print -r -- "$1"; else print -r -- "$2"; fi }
C="$H/Library/Containers/com.brother.PtouchEditor"

# Feste Pfade statt einer Suche nach „brother“, die auch Fremdes träfe / fixed paths instead of searching for “brother”
Z=(
  "$W/Applications/P-touch Editor.app" "$W/Applications/P-touch Update Software" "$W/Applications/P-touch Update Software.app"
  "$W/Library/Application Support/P-touch Editor" "$W/Library/Printers/Brother"
  "$W/Library/Printers/PPDs/Contents/Resources/Brother "{PT,QL}-*\ CUPS.gz
  "$C" "$H/Library/Group Containers/group.com.brother.label.data"
  "$H/Library/Application Scripts/"{com.brother.PtouchEditor,group.com.brother.label.data}
  "$H/Library/Preferences/P-touch Update Software" "$H/Library/Preferences/"com.brother.{P-touch,Ptouch,utilities.StatusMonitor,utility.BrStatusMonitor}*
  "$H/Library/Caches/"com.brother.{P-touch,Ptouch}* "$H/Library/HTTPStorages/"com.brother.{P-touch,Ptouch}* "$H/Library/Saved Application State/"com.brother.{P-touch,Ptouch}*
  "$H/Library/Application Support/CrashReporter/P-touch "*.plist
)
V=(); for f in $Z; do [[ -e "$f" ]] && V+=("$f"); done

# Drucker, die Brothers Filter benutzen / printers using Brother’s filters
Q=()
if [[ -z "$W" ]]; then
  for p in ${(f)"$(lpstat -e 2>/dev/null)"}; do
    d=/etc/cups/ppd/$p.ppd; [[ -r $d ]] && grep -q '/Library/Printers/Brother/' $d || continue
    if ! grep -qE '^\*NickName: *"Brother (QL|PT)-' $d; then
      T "„$p“ ist ein anderer Brother-Drucker und braucht denselben Ordner. Es wird nichts entfernt." "“$p” is a different Brother printer and needs the same folder. Nothing will be removed."; exit 1; fi
    Q+=($p); v="$H/Library/Preferences/com.apple.print.custompresets.forprinter.$p.plist"; [[ -e "$v" ]] && V+=("$v")
  done
fi
(( $#V + $#Q )) || { T "Nichts mehr da." "Nothing left."; exit 0; }

T "Drucker:" "Printers:"; for p in $Q; do print -r -- "  $p"; done; (( $#Q )) || print "  –"
T "In den Papierkorb:" "To the Trash:"
k=0; for f in $V; do if [[ "$f" == */PPDs/* ]]; then (( k++ )); else print -r -- "  ${f/#$H/~}  ($(du -sh "$f" 2>/dev/null | cut -f1 | tr -d ' '))"; fi; done
(( k )) && T "  $k Druckerbeschreibungen „Brother PT-…/QL-…“ in /Library/Printers/PPDs" "  $k printer descriptions “Brother PT-…/QL-…” in /Library/Printers/PPDs"
E=("$C"/Data/**/*.lbx(D.N))
(( $#E )) && { T "Ungesicherte Etiketten, werden vorher nach „Dokumente/P-touch gerettet“ kopiert:" "Unsaved labels, copied to “Documents/P-touch gerettet” first:"; for f in $E; do print -r -- "  ${f:t}"; done }
[[ "$1" == --zeigen ]] && exit 0

if [[ "$1" != --ja ]]; then
  print; T "Der Drucker „Brother QL-500 (QL-Etiketten)“ und Deine .lbx-Dateien bleiben." "The printer “Brother QL-500 (QL-Etiketten)” and your .lbx files stay."
  print -n -- "$(T "Alles entfernen? [j/N] " "Remove everything? [y/N] ")"; read -r a
  [[ "$a" == [jJyY]* ]] || { T "Abgebrochen, nichts geändert." "Cancelled, nothing changed."; exit 0; }
  [[ -n "$W" ]] || exec sudo -- "${0:A}" --ja
fi
[[ -n "$W" ]] || (( EUID == 0 )) || { T "Dafür ist ein Administrator nötig: sudo ${(q)0:A} --ja" "This needs an administrator: sudo ${(q)0:A} --ja"; exit 1; }
if [[ -z "$W" ]] && pgrep -qf '^(/Applications/P-touch |/Library/Printers/Brother/.*\.app/)'; then
  T "Ein Programm von Brother läuft noch. Bitte beenden und noch einmal starten." "A Brother app is still running. Please quit it and start again."; exit 1; fi

if (( $#E )); then
  r="$H/Documents/P-touch gerettet"; mkdir -p "$r" && cp -n "${E[@]}" "$r/"; ok=1
  for f in $E; do cmp -s "$f" "$r/${f:t}" || ok=0; done
  (( EUID == 0 )) && chown -R "$N" "$r"
  (( ok )) || { T "Die ungesicherten Etiketten ließen sich nicht kopieren. Es wurde nichts entfernt." "The unsaved labels could not be copied. Nothing was removed."; exit 1; }
fi
P="$H/.Trash/Brother $(date +%Y-%m-%d\ %H-%M-%S)"; mkdir -p "$P" || exit 1; fehlt=0
for p in $Q; do
  cp "/etc/cups/ppd/$p.ppd" "$P/"; lpstat -v "$p" > "$P/$p.txt" 2>/dev/null
  lpadmin -x "$p" || { T "Drucker nicht entfernt: $p" "Printer not removed: $p"; fehlt=1; }
done
for f in $V; do
  z="$P${${f#$W}:h}"; mkdir -p "$z"
  mv "$f" "$z/" 2>/dev/null || { T "Nicht verschoben: $f" "Not moved: $f"; fehlt=1; }
done
(( EUID == 0 )) && chown -R "$N" "$P" 2>/dev/null
if (( fehlt )); then T "Nicht alles ging. macOS schützt die Datenordner anderer Programme. Entweder die genannten Ordner im Finder selbst in den Papierkorb legen (Gehe zu → Gehe zum Ordner …) oder dem Programm, in dem dieses Fenster läuft, unter Systemeinstellungen → Datenschutz & Sicherheit den Festplattenvollzugriff geben und noch einmal starten." \
  "Not everything worked. macOS protects the data folders of other apps. Either move the listed folders to the Trash yourself in Finder (Go → Go to Folder …), or give the app this window runs in Full Disk Access in System Settings → Privacy & Security and start again."; fi
if (( fehlt )); then T "Nur teilweise entfernt. Im Papierkorb: ${P:t}" "Only partly removed. In the Trash: ${P:t}"; else T "Fertig. Im Papierkorb: ${P:t}" "Done. In the Trash: ${P:t}"; fi
exit $fehlt
