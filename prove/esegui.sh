#!/bin/zsh
# Lancia le prove che non hanno bisogno di un iPhone vero ne' degli IPSW.
#   Uso: ./prove/esegui.sh [nome di una prova]
# Nessun -e: una prova che fallisce va contata, non deve fermare le altre.
set -uo pipefail
cd "${0:A:h}/.."
L=$(mktemp -d); trap 'rm -rf "$L"' EXIT
solo="${1:-}"
passate=0; fallite=0; saltate=0
ECID=0001111111111111; ECIDHEX=0x1111111111111
titolo() { print -r -- ""; print -r -- "--- $1" }
esito() { if [[ $1 -eq 0 ]]; then passate=$((passate+1)); else fallite=$((fallite+1)); print -r -- "  (uscita $1)"; fi }
voglio() { [[ -z $solo || $solo == $1 ]] }

# Una cartella tool finta: due file veri piu' impronte.txt, fatto come in compila.sh.
mkdir -p "$L/tool/bin"
cp Script/prepara.sh Script/chiavi.txt "$L/tool/"
(cd "$L/tool"; find . -type f -exec shasum -a 256 {} + > "$L/i"; mv "$L/i" impronte.txt)
cp prove/finti/gaster prove/finti/irecovery prove/finti/idevicerestore prove/finti/comune.sh "$L/tool/bin/"
chmod +x "$L/tool/bin/"gaster "$L/tool/bin/"irecovery "$L/tool/bin/"idevicerestore

if voglio traduzioni; then
titolo "traduzioni: ogni frase mostrata ha una versione inglese"
if swiftc -O -parse-as-library Sources/Lingua.swift prove/traduzioni.swift -o "$L/traduzioni" 2>"$L/e"; then
    "$L/traduzioni" "$PWD"; esito $?
else sed 's/^/  /' "$L/e"; esito 1; fi
fi

if voglio cache; then
titolo "cache: l'IPSW gia' costruito sopravvive alla chiusura dell'app"
if swiftc -D PROVA -swift-version 5 -parse-as-library \
       Sources/Motore.swift Sources/Downgrade.swift Sources/Telefono.swift Sources/Lingua.swift \
       prove/cache.swift -o "$L/cache" 2>"$L/e"; then
    "$L/cache" "$L/tool" "$L/archivio-cache"; esito $?
else sed 's/^/  /' "$L/e"; esito 1; fi
fi

# --- gli scenari, tutti sullo stesso programma
print -r -- ""; print -r -- "compilo gli scenari..."
if ! swiftc -D PROVA -swift-version 5 -parse-as-library \
        Sources/Motore.swift Sources/Downgrade.swift Sources/Telefono.swift Sources/Lingua.swift \
        prove/scenari.swift -o "$L/scenari" 2>"$L/e"; then
    sed 's/^/  /' "$L/e"; print -r -- "  gli scenari non compilano: li salto tutti"; fallite=$((fallite+1))
    print -r -- ""; print -r -- "=== $passate passate, $fallite fallite ==="; exit 1
fi

# Allestisce un iPhone finto gia' disgelabile: IPSW pronto, file di avvio nel cantiere.
allestisci() {
    local caso=$1 arch="$L/a-$1" usb="$L/usb-$1" dev
    rm -rf "$arch"; dev="$arch/dispositivi/$ECIDHEX"
    mkdir -p "$dev/cantiere/boot"
    print -r -- "ipsw finto"   > "$dev/iOS7.ipsw"
    print -r -- "impronta"     > "$dev/iOS7.ipsw.sha256"
    for f in iBSS-restore iBEC-restore; do print -r -- "$f" > "$dev/cantiere/$f.img4"; done
    for f in iBSS iBEC DeviceTree Kernelcache; do print -r -- "$f finto" > "$dev/cantiere/boot/$f.img4"; done
    # Scheda 00 = n51ap = GSM, 02 = n53ap = Global: il caso "modello" prova proprio il GSM.
    local bdid=02; [[ $caso == modello ]] && bdid=00
    # Parte in DFU gia' sbloccato: il Motore salta la guida e checkm8.
    print -r -- "1227 CPID:8960 CPRV:11 CPFM:03 SCEP:01 BDID:$bdid ECID:$ECID SRTG:[iBoot-1704.10] PWND:[checkm8]" > "$usb"
    # "altro-iphone": il secondo c'e' gia' in partenza, il downgrade non deve nemmeno cominciare.
    [[ $caso == altro-iphone ]] && print -r -- "1281 CPID:8015 CPRV:11 CPFM:03 SCEP:01 BDID:0C ECID:0009999999999999" >> "$usb"
    # printf e non print -r: con -r il \n resterebbe scritto a lettere e i finti non saprebbero il caso.
    printf "STATO='%s'\nCASO='%s'\nECID='%s'\n" "$usb" "$caso" "$ECID" > "$L/tool/bin/.prova"
}

scenario() {
    voglio "$1" || return
    titolo "$1: $2"
    allestisci "$1"
    "$L/scenari" "$1" "$L/tool" "$L/a-$1" "$L/usb-$1" "$L/presa-che-non-esiste" 2>&1 \
        | grep -v "^[0-9][0-9]:" | sed 's/^/  /'
    esito ${pipestatus[1]}
}

scenario modello      "un 5s GSM in DFU viene riconosciuto come iPhone6,1"
scenario successo     "ripristino riuscito: ECID giusto, percentuale sempre avanti, file di avvio in uso"
scenario guasto-prima "si rompe prima di scrivere: l'iPhone non e' stato toccato"
scenario guasto-dopo  "si rompe a meta': cancellato in parte, nessun avvio proposto"
scenario senza-DONE   "esce bene ma senza l'ultima riga: va considerato fallito lo stesso"
scenario altro-iphone "c'e' un altro dispositivo: non deve partire affatto"
scenario altro-tardi  "l'altro dispositivo spunta dopo: si deve fermare lo stesso"

titolo "non eseguite qui, e perche'"
if python3 -c "import paramiko" 2>/dev/null; then pk="c'e'"; else pk="non installato"; fi
print -r -- "  nuovo, nuovo-*  l'iPhone finto vuole paramiko ($pk) e i due IPSW veri, 4,5 GB"
print -r -- "  avvio           servono i file di avvio veri di un iPhone gia' disgelato"
print -r -- "  Queste NON sono passate: non sono state provate."
saltate=2

print -r -- ""
print -r -- "=== $passate passate, $fallite fallite, $saltate non provate ==="
exit $(( fallite > 0 ))
