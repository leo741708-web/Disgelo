#!/bin/zsh
# Uso: ./compila.sh [dove mettere Disgelo.app]
# FIRMA="Developer ID Application: ..." ./compila.sh   firma per la notarizzazione Apple; senza, firma locale.
# L'app non contiene file di Apple ne' dati di nessun iPhone.
set -euo pipefail
cd "${0:A:h}"
DEST="${1:-$PWD/build}"; FIRMA="${FIRMA:--}"
APP="$DEST/Disgelo.app"; TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
N="$TMP/Disgelo.app/Contents"; mkdir -p "$N/MacOS" "$N/Resources/tool/bin" "$DEST"
# GUI universale: arm64 (Apple Silicon) + x86_64 (Intel), unite con lipo.
swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macosx11.0 -file-prefix-map "$PWD=." -Xlinker -rpath -Xlinker @executable_path/../Frameworks Sources/*.swift -o "$N/MacOS/Disgelo.arm64"
swiftc -O -swift-version 5 -parse-as-library -target x86_64-apple-macosx11.0 -file-prefix-map "$PWD=." -Xlinker -rpath -Xlinker @executable_path/../Frameworks Sources/*.swift -o "$N/MacOS/Disgelo.x86_64"
lipo -create "$N/MacOS/Disgelo.arm64" "$N/MacOS/Disgelo.x86_64" -output "$N/MacOS/Disgelo"
rm "$N/MacOS/Disgelo.arm64" "$N/MacOS/Disgelo.x86_64"
# Concorrenza di Swift: libswift_Concurrency.dylib e' entrata nel sistema con macOS 12.
# Su Big Sur 11 non c'e', e il linker la cerca via @rpath: senza questa copia dentro il
# bundle l'app si avvia e poi crepa al primo await. La dipendenza e' debole, quindi il
# guasto non si vede al lancio ma piu' tardi, ed e' per questo che era sfuggita.
TC="$(dirname "$(dirname "$(xcrun -f swiftc)")")"
CONC="$TC/lib/swift-5.5/macosx/libswift_Concurrency.dylib"
if [[ ! -f $CONC ]]; then
    echo "ERRORE: manca la libreria di compatibilita' $CONC"
    echo "        senza, l'app non funziona su macOS 11. Installa gli strumenti da riga di comando."
    exit 1
fi
mkdir -p "$N/Frameworks"; cp "$CONC" "$N/Frameworks/"
for i in 0 1 2 3; do cp "art/render/$i.png" "$N/Resources/"; done
mkdir "$TMP/D.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s art/render/icona.png --out "$TMP/D.iconset/icon_${s}x$s.png" >/dev/null
  sips -z $((s*2)) $((s*2)) art/render/icona.png --out "$TMP/D.iconset/icon_${s}x$s@2x.png" >/dev/null
done
iconutil -c icns "$TMP/D.iconset" -o "$N/Resources/Disgelo.icns"
cp strumenti/* "$N/Resources/tool/bin/"
cp Script/prepara.sh Script/apple.n51ap.txt Script/apple.n51ap.7.0.6.txt Script/apple.n53ap.txt Script/apple.n53ap.7.0.6.txt Script/chiavi.txt "$N/Resources/tool/"
mkdir "$N/Resources/tool/jailbreak"; cp jailbreak/* "$N/Resources/tool/jailbreak/"
mkdir "$N/Resources/en.lproj" "$N/Resources/it.lproj"; for l in en it; do echo '"CFBundleName" = "Disgelo";' > "$N/Resources/$l.lproj/InfoPlist.strings"; done
cp LICENZE.md "$N/Resources/"; cp -R licenze "$N/Resources/licenze"
xattr -cr "$TMP/Disgelo.app"; chmod -R u+rwX "$TMP/Disgelo.app"; chmod +x "$N/Resources/tool/bin/"* "$N/Resources/tool/prepara.sh"
O=(); [[ "$FIRMA" != - ]] && O=(--options runtime --timestamp)
for b in "$N/Resources/tool/bin/"*; do codesign --force $O -s "$FIRMA" "$b" 2>/dev/null; done
strip -x "$N/MacOS/Disgelo"
(cd "$N/Resources/tool"; find . -type f -exec shasum -a 256 {} + > "$TMP/i"; mv "$TMP/i" impronte.txt)
cat > "$N/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Disgelo</string><key>CFBundleDisplayName</key><string>Disgelo</string>
<key>CFBundleIdentifier</key><string>local.disgelo.app</string><key>CFBundleExecutable</key><string>Disgelo</string>
<key>CFBundleIconFile</key><string>Disgelo</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.2</string><key>CFBundleVersion</key><string>34</string>
<key>CFBundleDevelopmentRegion</key><string>en</string><key>CFBundleLocalizations</key><array><string>en</string><string>it</string></array><key>LSMinimumSystemVersion</key><string>11.0</string><key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force $O -s "$FIRMA" "$N/Frameworks/libswift_Concurrency.dylib"
codesign --force $O -s "$FIRMA" "$TMP/Disgelo.app"; codesign --verify --strict "$TMP/Disgelo.app"
[[ -d "$APP" ]] && rm -rf "$APP"
ditto "$TMP/Disgelo.app" "$APP"; echo "Creata: $APP"
