# Letto da tutti i finti strumenti: dice dov'e' il file delle voci USB e quale scenario si sta provando.
# Lo scrive prove/esegui.sh accanto ai finti, cosi' si trova da $0 comunque sia la cartella di lavoro.
D="$(cd "$(dirname "$0")" && pwd)"
. "$D/.prova"              # definisce STATO (file delle voci USB), CASO ed ECID
dfu()      { printf '1227 CPID:8960 CPRV:11 CPFM:03 SCEP:01 BDID:02 ECID:%s SRTG:[iBoot-1704.10] PWND:[checkm8]\n' "$ECID" > "$STATO"; }
recovery() { printf '1281 CPID:8960 CPRV:11 CPFM:03 SCEP:01 BDID:02 ECID:%s SRTG:[iBoot-1704.10]\n' "$ECID" > "$STATO"; }
altro()    { printf '1281 CPID:8015 CPRV:11 CPFM:03 SCEP:01 BDID:0C ECID:0009999999999999\n' >> "$STATO"; }
