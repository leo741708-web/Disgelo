# Disgelo

[English](README.md)

App per Mac che riporta l'**iPhone 5s** (GSM e Global) a **iOS 7.0.6**, con codice e Touch ID funzionanti, jailbreak con Cydia facoltativo, e lo riaccende a ogni riavvio.

Gratuita e non ufficiale. Non è collegata ad Apple. La usi a tuo rischio.

Disgelo gestisce da solo tutto lo sblocco via SEP bridge, dentro un downgrade tethered: ripristino, jailbreak e avvio in un'unica app, con un click.

## Prima di iniziare

- **Cancella tutto l'iPhone.** I backup di iOS più recenti non si ripristinano su iOS 7.
- **È un downgrade "tethered".** Se l'iPhone si spegne o si scarica, resta in Recovery finché non lo riaccendi con il Mac e Disgelo.
- **Non usarlo come telefono principale.** iOS 7 non riceve aggiornamenti di sicurezza e molte app non funzionano più.
- Si può tornare a iOS 12.5.8 dal Finder, finché Apple lo firma.

## Lingua

Italiano se il Mac è in italiano, altrimenti inglese. Per cambiarla solo in Disgelo: Impostazioni di Sistema → Generali → Lingua e Zona → Applicazioni.

## Cosa serve

- iPhone 5s Global, `iPhone6,2`: A1457, A1518, A1528 o A1530.
- iPhone 5s GSM, `iPhone6,1`: A1453 o A1533 — **supportato, ma non ancora provato su un iPhone vero** (il Global sì).
- Mac con macOS 11 Big Sur o successivo — chip Apple o Intel. Su chip Apple serve anche Rosetta (l'app ti aiuta a installarla).
- Un cavo USB, internet e circa 21 GB liberi.
- L'iPhone **attivato e con jailbreak**, una volta sola, per copiare i dati di attivazione.

## Come si fa

1. Sull'iPhone disattiva Trova il mio iPhone ed esci da iCloud.
2. Fai il jailbreak e installa OpenSSH. Con checkra1n OpenSSH non serve. Guida: <https://ios.cfw.guide>
3. Apri Disgelo, collega l'iPhone e premi **Inizia**.
4. Premi **Copia…** per i dati di attivazione e **Scarica** per i file di iOS, che arrivano da Apple.
5. Premi **Prepara**: pochi minuti, l'iPhone non viene toccato.
6. Se vuoi anche Cydia, lascia spuntato **Installa il jailbreak (Cydia)**.
7. Conferma la cancellazione e segui la guida per il DFU. Il ripristino dura circa 10 minuti.
8. Premi **Avvia iOS 7.0.6**.

## Se qualcosa non va

- **Torna in Recovery durante lo sblocco:** chiudi Spotify in tutti gli account del Mac, cambia porta o cavo e riprova.
- **Il DFU non parte:** capita spesso le prime volte. Lascia i tasti e riprova.
- **Il ripristino si interrompe:** l'iPhone non è rovinato. Rimettilo in DFU e riprova.
- **Chiedere aiuto:** apri *Registro* e premi *Copia*. La copia nasconde i codici del tuo iPhone; il file `~/Library/Logs/Disgelo.log` invece no.

## I tuoi dati

Restano sul Mac, in `~/Library/Application Support/Disgelo`. La cartella `dispositivi` contiene i dati di attivazione del tuo iPhone: **fanne una copia e non pubblicarla**.

## Per chi sviluppa

- `./compila.sh [destinazione]` crea l'app; bastano i Command Line Tools.
- `Sources/Telefono.swift`: usbmuxd, lockdown e SSH via cavo. `Motore.swift`: rilevamento e avvio. `Downgrade.swift`: preparazione e ripristino. `Vista.swift`, `Neve.swift`: interfaccia. `Lingua.swift`: traduzione inglese.
- `Script/prepara.sh`: prepara firma, file di avvio e IPSW; non tocca l'iPhone.
- `prove/`: prove con un iPhone finto (`-D PROVA`, serve paramiko).
- `Disgelo --demo` mostra l'app senza iPhone.

Basata sul lavoro di pwnerblu e sul SEP bridge di Dethrider. Crediti completi e licenze in `LICENZE.md`.
