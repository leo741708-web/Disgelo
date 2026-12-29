#!/bin/bash
# Preparazione dei file per iOS 7.0 e 7.0.6 sul 5s: iPhone6,1 (n51ap, GSM) e iPhone6,2 (n53ap, Global).
# Derivato dal lavoro di pwnerblu (Apache 2.0), modificato: vedi LICENZE.md.
# Non tocca mai l'iPhone. Le righe che iniziano con @@ sono i passi mostrati dall'app.
#   prepara.sh firma    <tool> <modello> <ecid> <uscita> <ipsw 12.5.8>
#   prepara.sh sorgenti <tool> <modello> <ipsw> <apple> [ver]
#   prepara.sh avvio    <tool> <modello> <im4m> <uscita> <apple> [ver]
#   prepara.sh ipsw     <tool> <modello> <ipsw> <ipsw 12.5.8> <uscita.ipsw> <dati> <jb> [ver]
set -euo pipefail
# Dentro i blocchi composti bash 3.2 riporta la riga del "fi", non quella vera: meglio nessun numero che uno sbagliato.
trap 'echo "ERRORE nel comando: $BASH_COMMAND"' ERR
fase="$1"; tool="$2"; modello="$3"; B="$tool/bin"
# ap = etichetta scheda nei nomi dei file; kc = suffisso del kernelcache.
case "$modello" in
    iPhone6,1) ap=n51ap; kc=n51;;
    iPhone6,2) ap=n53ap; kc=n53;;
    *) echo "ERRORE: modello non gestito ($modello)"; exit 1;;
esac
ver=7.0   # versione iOS scelta; le fasi sorgenti/avvio/ipsw la ricevono come ultimo argomento
chiave() { grep "^$1:" "$tool/chiavi.txt" | cut -d: -f2 | xargs; }
k7() { chiave "$1-$ver-$ap"; }   # chiave della versione in uso per il modello in uso
pieno() { for f in "$@"; do [[ -s "$f" ]] || { echo "ERRORE: manca $f"; exit 1; }; done; }

if [[ $fase == firma ]]; then
    ecid="$4"; out="$5"; ipsw12="${6:-}"; mkdir -p "$out/shsh"; cd "$out"
    echo "@@ Chiedo ad Apple la firma di iOS 12.5.8"
    # Se deve ricavarsi da se' l'elenco dei firmware, tsschecker 0.439.0 va in segfault dentro
    # libcurl (fwrite su un FILE* non valido) sui macOS recenti. Dandogli il BuildManifest
    # dell'IPSW 12.5.8 che abbiamo gia' non scarica nulla e il problema non si presenta.
    manifest=""
    if [[ -n $ipsw12 && -f $ipsw12 ]]; then
        unzip -p "$ipsw12" BuildManifest.plist > BuildManifest.plist 2>/dev/null || true
        if [[ -s BuildManifest.plist ]]; then manifest=BuildManifest.plist; fi
    fi
    t=0
    if [[ -n $manifest ]]; then
        "$B/tsschecker" -d "$modello" -s -e "$ecid" -m "$manifest" --save-path shsh -b || t=$?
    else
        "$B/tsschecker" -d "$modello" -s -e "$ecid" -i 12.5.8 --save-path shsh -b || t=$?
    fi
    # Uscita >= 128 vuol dire ucciso da un segnale: e' un guasto dello strumento, non una risposta di Apple.
    if [[ $t -ge 128 ]]; then
        echo "ERRORE: Lo strumento che chiede la firma si e' interrotto da solo: e' un guasto suo, non un rifiuto di Apple."
        exit 1
    fi
    s=$(find shsh -type f -name '*.shsh2' | head -n 1)
    if [[ -z "$s" ]]; then
        if [[ $t -ne 0 ]]; then echo "ERRORE: Lo strumento che chiede la firma e' fallito senza salvarla: il Registro dice perche'."
        else echo "ERRORE: Apple non firma piu' iOS 12.5.8"; fi
        exit 1
    fi
    "$B/img4tool" -s "$s" -e -m im4m; pieno im4m

elif [[ $fase == sorgenti ]]; then
    ipsw7="$4"; out="$5"; ver="${6:-7.0}"; mkdir -p "$out/avvio7" "$out/dfu103"; cd "$out"
    imp="$tool/apple.$ap.txt"; [[ $ver == 7.0 ]] || imp="$tool/apple.$ap.$ver.txt"
    # Le impronte permettono di riusare i file gia' presi e di accorgersi se sono cambiati (o se cambia versione).
    if ! shasum -s -c "$imp" 2>/dev/null; then
        echo "@@ Prendo i file originali di Apple"
        unzip -qo -j "$ipsw7" "Firmware/dfu/iBSS.$ap.RELEASE.im4p" "Firmware/dfu/iBEC.$ap.RELEASE.im4p" \
            "Firmware/all_flash/all_flash.$ap.production/DeviceTree.$ap.im4p" "kernelcache.release.$kc" -d avvio7
        url=http://appldnld.apple.com/ios10.3/091-02949-20170327-7584B286-0D86-11E7-A4FA-7ECE122AC769/iPhone_4.0_64bit_10.3_14E277_Restore.ipsw
        for x in iBSS iBEC; do (cd dfu103; rm -f "$x.iphone6.RELEASE.im4p"; "$B/pzb" -g "Firmware/dfu/$x.iphone6.RELEASE.im4p" "$url" > /dev/null); done
        shasum -s -c "$imp" || { echo "ERRORE: i file di Apple non corrispondono a quelli attesi"; exit 1; }
    fi

elif [[ $fase == avvio ]]; then
    im4m="$4"; out="$5"; ver="${7:-7.0}"; w="$out/lavoro"; b="$out/boot"; mkdir -p "$w" "$b"; cd "$w"
    S="$6/avvio7"; D="$6/dfu103"
    echo "@@ Preparo i file di avvio di iOS $ver"
    "$B/img4" -i "$S/iBSS.$ap.RELEASE.im4p" -o iBSS.raw -k "$(k7 ibss)"
    "$B/img4" -i "$S/iBEC.$ap.RELEASE.im4p" -o iBEC.raw -k "$(k7 ibec)"
    "$B/img4" -i "$S/DeviceTree.$ap.im4p" -o DeviceTree.im4p -k "$(k7 dtre)" -D
    "$B/img4" -i "$S/kernelcache.release.$kc" -o kernel.raw -k "$(k7 krnl)"
    "$B/img4" -i "$S/kernelcache.release.$kc" -o kernel.im4p -k "$(k7 krnl)" -D
    "$B/ipatcher" iBSS.raw iBSS.patch
    "$B/ipatcher" iBEC.raw iBEC.patch -b "-v"
    "$B/img4" -i iBSS.patch -o "$b/iBSS.img4" -A -T ibss -M "$im4m"
    "$B/img4" -i iBEC.patch -o "$b/iBEC.img4" -A -T ibec -M "$im4m"
    "$B/img4" -i DeviceTree.im4p -o "$b/DeviceTree.img4" -T rdtr -M "$im4m"
    "$B/sepbridge" patch kernel kernel.raw kernel.patch
    "$B/kerneldiff2" kernel.raw kernel.patch kernel.diff > diff.txt; tail -n 1 diff.txt
    # iOS 7.0.6 non vuole il flag -J nell'img4 del kernel di avvio (come in surrealra1n).
    J=-J; if [[ $ver == 7.0.6 ]]; then J=; fi
    "$B/img4" -i kernel.im4p -o "$b/Kernelcache.img4" -T rkrn -P kernel.diff $J -M "$im4m" || true
    pieno "$b/iBSS.img4" "$b/iBEC.img4" "$b/DeviceTree.img4" "$b/Kernelcache.img4"
    # img4 puo' uscire con un avviso: controllo che il kernel scritto sia davvero quello modificato.
    "$B/img4" -i "$b/Kernelcache.img4" -o controllo.raw; cmp controllo.raw kernel.patch

    echo "@@ Preparo i file per entrare nel ripristino"
    for x in iBSS iBEC; do
        k=$(echo "$x" | tr '[:upper:]' '[:lower:]')
        "$B/img4" -i "$D/$x.iphone6.RELEASE.im4p" -o "$x.dec" -k "$(chiave "$k-10.3")"
        "$B/iBoot64Patcher" "$x.dec" "$x.r"
        "$B/img4" -i "$x.r" -o "$out/$x-restore.img4" -A -T "$k" -M "$im4m"
    done
    pieno "$out/iBSS-restore.img4" "$out/iBEC-restore.img4"

elif [[ $fase == ipsw ]]; then
    uscita="$6"; w="$uscita.lavoro"; rm -rf "${w:?}"; mkdir -p "$w"; trap 'rm -rf "${w:?}"' EXIT
    ipsw7="$4"; ipsw12="$5"; dati="$7"; jb="${8:-0}"; ver="${9:-7.0}"; cd "$w"
    FS=038-87199-058.dmg; RD=038-87170-068.dmg
    echo "@@ Estraggo iOS $ver"
    unzip -q "$ipsw7" -d tmp1
    grande() { find "$1" -type f -name '*.dmg' ! -name '._*' -exec stat -f '%z %N' {} + | awk -v m="$2" '!m || $1 < m' | sort -nr | head -n 1 | cut -d' ' -f2-; }
    root=$(grande tmp1 0); ram=$(grande tmp1 10370000); pieno "$root" "$ram"
    echo "@@ Estraggo iOS 12.5.8"
    # Il disco di sistema 12.5.8 viene sostituito per intero: non serve estrarlo.
    unzip -q "$ipsw12" -d tmp2 -x "$FS"; pieno "tmp2/$RD"
    echo "@@ Modifico i caricatori e il kernel di ripristino"
    "$B/img4" -i "tmp1/Firmware/dfu/iBSS.$ap.RELEASE.im4p" -o tmp1/iBSS.raw -k "$(k7 ibss)"
    "$B/img4" -i "tmp1/Firmware/dfu/iBEC.$ap.RELEASE.im4p" -o tmp1/iBEC.raw -k "$(k7 ibec)"
    "$B/ipatcher" tmp1/iBSS.raw tmp1/iBSS.patch
    "$B/ipatcher" tmp1/iBEC.raw tmp1/iBEC.patch -b "rd=md0 debug=0x2014e -v wdt=-1 nand-enable-reformat=1 -restore amfi=0xff cs_enforcement_disable=1"
    "$B/img4" -i tmp1/iBSS.patch -o tmp2/Firmware/dfu/iBSS.iphone6.RELEASE.im4p -A -T ibss
    "$B/img4" -i tmp1/iBEC.patch -o tmp2/Firmware/dfu/iBEC.iphone6.RELEASE.im4p -A -T ibec
    "$B/img4" -i "tmp1/Firmware/all_flash/all_flash.$ap.production/DeviceTree.$ap.im4p" -o tmp1/DeviceTree.raw -k "$(k7 dtre)"
    "$B/img4" -i tmp1/DeviceTree.raw -o "tmp2/Firmware/all_flash/DeviceTree.$ap.im4p" -A -T rdtr
    "$B/img4" -i "tmp1/kernelcache.release.$kc" -o tmp1/kernel.raw -k "$(k7 krnl)"
    "$B/img4" -i "tmp1/kernelcache.release.$kc" -o tmp1/kernel.im4p -k "$(k7 krnl)" -D
    "$B/sepbridge" patch restore-kernel tmp1/kernel.raw tmp1/kernel.patch
    # iOS 7.0.6: kerneldiff2 e img4 senza -J; iOS 7.0: kerneldiff e img4 con -J (come in surrealra1n).
    if [[ $ver == 7.0.6 ]]; then
        "$B/kerneldiff2" tmp1/kernel.raw tmp1/kernel.patch tmp1/kernel.diff > tmp1/diff.txt
        "$B/img4" -i tmp1/kernel.im4p -o tmp2/kernelcache.release.iphone6 -T rkrn -P tmp1/kernel.diff || true
    else
        "$B/kerneldiff" tmp1/kernel.raw tmp1/kernel.patch tmp1/kernel.diff > tmp1/diff.txt
        "$B/img4" -i tmp1/kernel.im4p -o tmp2/kernelcache.release.iphone6 -T rkrn -P tmp1/kernel.diff -J || true
    fi
    "$B/img4" -i tmp2/kernelcache.release.iphone6 -o tmp1/controllo.raw; cmp tmp1/controllo.raw tmp1/kernel.patch
    "$B/img4" -i "$ram" -o tmp1/ramdisk.raw -k "$(k7 rdsk)"
    "$B/hfsplus" tmp1/ramdisk.raw grow 40000000
    "$B/hfsplus" tmp1/ramdisk.raw extract usr/sbin/asr tmp1/asr
    "$B/asr64_patcher" tmp1/asr tmp1/asr_patched
    "$B/hfsplus" tmp1/ramdisk.raw rm usr/sbin/asr
    "$B/hfsplus" tmp1/ramdisk.raw add tmp1/asr_patched usr/sbin/asr
    "$B/hfsplus" tmp1/ramdisk.raw chmod 100755 usr/sbin/asr
    "$B/img4" -i tmp1/ramdisk.raw -o "tmp2/$RD" -A -T rdsk
    echo "@@ Decifro il sistema di iOS $ver"
    "$B/dmg" extract "$root" tmp1/rootfs.raw -k "$(k7 fstm)" > tmp1/dmg.txt
    rm "$root"
    H() { "$B/hfsplus" tmp1/rootfs.raw "$@"; }
    H grow 2500000000
    H rm System/Library/CoreServices/powerd.bundle/powerd
    H rm System/Library/LaunchDaemons/com.apple.powerd.plist
    if [ -f "$dati/activation_record.plist" ]; then
        echo "@@ Inserisco i dati di attivazione"
        H mkdir private/var/root/Library/Lockdown/activation_records
        H mkdir private/var/mobile/Library/FairPlay/iTunes_Control/iTunes
        H mkdir private/var/wireless
        H mkdir private/var/wireless/Library
        H mkdir private/var/wireless/Library/Preferences
        A=private/var/root/Library/Lockdown/activation_records/activation_record.plist
        I=private/var/mobile/Library/FairPlay/iTunes_Control/iTunes/IC-Info.sisv
        C=private/var/wireless/Library/Preferences/com.apple.commcenter.device_specific_nobackup.plist
        # hfsplus non accetta percorsi con spazi in modo affidabile: copio qui i file.
        cp "$dati/activation_record.plist" a; cp "$dati/IC-Info.sisv" i
        cp "$dati/com.apple.commcenter.device_specific_nobackup.plist" c
        H add a "$A"; H add i "$I"; H add c "$C"
        H chmod 666 "$A"; H chmod 664 "$I"; H chmod 600 "$C"
        H extract "$A" a2; H extract "$I" i2; H extract "$C" c2; cmp a a2; cmp i i2; cmp c c2
    else
        # Nessun dato di attivazione (scelto dall'utente): l'iPhone si attiverà normalmente.
        echo "@@ Procedo senza dati di attivazione"
    fi
    if [ "$jb" = "1" ]; then
        # Jailbreak cucito nell'IPSW, fedele a surrealra1n/Legacy-iOS-Kit per iOS 7.x:
        # bootstrap Cydia (freeze) + untether evasi0n7 + marcatore .cydia_no_stash.
        # L'untether dipende dalla versione: -70 per 7.0, senza -70 per 7.0.6.
        echo "@@ Installo il jailbreak (Cydia)"
        unt="$tool/jailbreak/evasi0n7-untether-70.tar"; [[ $ver == 7.0 ]] || unt="$tool/jailbreak/evasi0n7-untether.tar"
        cp "$tool/jailbreak/freeze.tar.gz" freeze.tar.gz; gzip -df freeze.tar.gz
        H untar freeze.tar
        H untar "$unt"
        : > .cydia_no_stash; H add .cydia_no_stash .cydia_no_stash
    fi
    echo "@@ Ricompongo il sistema"
    "$B/dmg" build tmp1/rootfs.raw "tmp2/$FS" > tmp1/dmg.txt
    pieno "tmp2/$FS"; rm -rf tmp1
    echo "@@ Creo l'IPSW personalizzato"
    (cd tmp2 && zip -q -0 -r ../fatto.ipsw *)
    unzip -tqq fatto.ipsw
    mv fatto.ipsw "$uscita"
fi
echo "@@ Fatto"
