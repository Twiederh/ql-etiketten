#!/bin/zsh
# Baut QL-Etiketten.app (Apple-Chip) nach build/. INSTALL=1 kopiert sie zusätzlich nach /Applications.
# Builds QL-Etiketten.app (Apple silicon) into build/. INSTALL=1 also copies it to /Applications.
set -e
cd "${0:A:h}"
[[ -f Lokal.sh ]] && source ./Lokal.sh      # eigene Werte, siehe Lokal.sh.example / own values
swift build -c release --arch arm64
APP=build/QL-Etiketten.app; R=$APP/Contents/Resources
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$R" build/QL.iconset
cp "$(swift build -c release --arch arm64 --show-bin-path)/QLEtiketten" "$APP/Contents/MacOS/"
cp Info.plist "$APP/Contents/"; plutil -replace CFBundleVersion -string "$(date +%Y%m%d%H%M)" "$APP/Contents/Info.plist"
[[ -f build/QL.icns ]] || { swift icon.swift build/QL.iconset && iconutil -c icns build/QL.iconset -o build/QL.icns }
python3 treiber/ppd.py; cp build/QL.icns treiber/QL-500.ppd brother-entfernen.command "$R/"
ID=$(security find-identity -v -p codesigning | awk '/Developer ID Application/{print $2; exit}')
# Nur bei geänderter Quelle neu, sonst hielte die App den eingerichteten Treiber nach jedem Bau für veraltet.
# Only rebuilt when the source changes, otherwise the app would call the installed driver outdated after every build.
F=build/rastertoql500
if [[ ! -f $F || treiber/rastertoql500.c -nt $F ]]; then
  clang -O2 -Wall -Wextra -Wno-deprecated-declarations -arch arm64 -mmacosx-version-min=14.0 treiber/rastertoql500.c -lcups -o $F.neu
  codesign --force --options runtime ${ID:+--timestamp} --sign "${ID:--}" $F.neu; mv $F.neu $F
fi
cp $F "$R/"
codesign --force --options runtime --sign "${ID:--}" "$APP"
codesign --verify --strict "$APP" && echo "Fertig: $PWD/$APP ($(plutil -extract CFBundleVersion raw "$APP/Contents/Info.plist"))"
if [[ "$INSTALL" == 1 ]]; then ditto "$APP" /Applications/QL-Etiketten.app && echo "Installiert: /Applications/QL-Etiketten.app"; fi

# WEITERGABE=1: von Apple beglaubigen, DMG erstellen und nach $APPS_URL hochladen (UPLOAD=0 schaltet das Hochladen ab).
# WEITERGABE=1: notarise, create a DMG and upload it to $APPS_URL (UPLOAD=0 skips the upload).
if [[ "$WEITERGABE" == 1 ]]; then
  [[ -n "$ID" ]] || { echo "Zertifikat „Developer ID Application“ fehlt"; exit 1; }
  D=build/QL-Etiketten.dmg
  beglaubigen() { local a; a=$(xcrun notarytool submit "$1" --keychain-profile "$NOTAR_PROFIL" --wait 2>&1) || true
    [[ "$a" == *"status: Accepted"* ]] || { echo "Beglaubigung gescheitert:"; echo "$a"; exit 1; } }
  codesign --force --options runtime --timestamp --sign "$ID" "$APP"
  ditto -c -k --keepParent "$APP" build/app.zip; beglaubigen build/app.zip; xcrun stapler staple -q "$APP"
  spctl -a -t exec "$APP"
  rm -rf build/dmg; mkdir build/dmg; ditto "$APP" build/dmg/QL-Etiketten.app; ln -s /Applications build/dmg/Applications
  hdiutil create -quiet -volname QL-Etiketten -srcfolder build/dmg -ov -format UDZO $D
  codesign --force --timestamp --sign "$ID" $D; beglaubigen $D; xcrun stapler staple -q $D
  echo "Beglaubigt: $PWD/$D"
  if [[ -n "$APPS_URL" && "${UPLOAD:-1}" == 1 ]]; then
    curl -sSf -F "file=@$D" "$APPS_URL/upload" >/dev/null
    curl -sSf "$APPS_URL/download/QL-Etiketten.dmg" | cmp - $D && echo "Hochgeladen: $APPS_URL/download/QL-Etiketten.dmg"
  fi
fi
