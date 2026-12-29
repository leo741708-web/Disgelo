import Foundation

/// I testi dell'app sono scritti in italiano e tradotti qui, al momento di mostrarli.
/// La lingua è quella del Mac: italiano se è italiano, altrimenti inglese. `{}` sta per una parte variabile.
let inItaliano = Bundle.main.preferredLocalizations.first?.hasPrefix("it") ?? false

func tr(_ s: String) -> String { inItaliano ? s : inglese(s) }

func inglese(_ s: String) -> String {
    if let t = dizionario[s] { return t }
    for m in modelli {
        guard let r = m.cerca.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { continue }
        var pezzi = m.inglese.components(separatedBy: "{}"), out = pezzi.removeFirst()
        for (i, p) in pezzi.enumerated() { out += (Range(r.range(at: i + 1), in: s).map { inglese(String(s[$0])) } ?? "") + p }
        return out
    }
    return s
}

/// Traduce le righe del registro, che iniziano con l'ora.
func trRegistro(_ s: String) -> String {
    guard !inItaliano else { return s }
    return s.components(separatedBy: "\n").map { r in
        guard let i = r.range(of: "  ") else { return inglese(r) }
        return r[..<i.upperBound] + inglese(String(r[i.upperBound...]))
    }.joined(separator: "\n").replacingOccurrences(of: "[codice]", with: "[code]")
}

private let modelli: [(cerca: NSRegularExpression, inglese: String)] = dizionario.filter { $0.key.contains("{}") }
    .sorted { $0.key.count > $1.key.count }
    .map { k, v in (try! NSRegularExpression(pattern: "^" + k.components(separatedBy: "{}").map(NSRegularExpression.escapedPattern).joined(separator: "(.*?)") + "$", options: .dotMatchesLineSeparators), v) }

private let dizionario: [String: String] = [
    // Finestra
    "Neve accesa": "Snow on", "Neve spenta": "Snow off", "Accende o spegne la neve": "Turns the snow on or off",
    "Registro": "Log", "Crediti": "Credits", "Copia": "Copy", "Chiudi": "Close", "Fine": "Done", "Indietro": "Back", "Annulla": "Cancel", "Riprova": "Try again",
    "iPhone 5s acceso": "iPhone 5s turned on", "iPhone 5s nel ghiaccio": "iPhone 5s frozen in ice",
    "Ancora niente da mostrare.": "Nothing to show yet.", "La copia non contiene i codici del tuo iPhone.": "The copy leaves out your iPhone's identifiers.",
    "Nascondi Disgelo": "Hide Disgelo", "Esci da Disgelo": "Quit Disgelo",
    // Inizio
    "Collega l'iPhone 5s": "Connect your iPhone 5s",
    "Disgelo riporta l'iPhone 5s, GSM o Global, a iOS 7.0.6: codice e Touch ID funzionanti, jailbreak con Cydia se lo vuoi. Collegalo al Mac con il cavo USB.": "Disgelo takes the iPhone 5s, GSM or Global, back to iOS 7.0.6: a working passcode and Touch ID, plus a Cydia jailbreak if you want one. Connect it to your Mac with the USB cable.",
    "iPhone 5s trovato": "iPhone 5s found",
    "Ha iOS {}. Ti accompagno passo per passo nel downgrade a iOS {}. Prima di cancellare qualcosa ti chiedo conferma.": "It runs iOS {}. You'll be guided step by step through the downgrade to iOS {}. Nothing is erased until you confirm.",
    "È in Recovery o in DFU. Se devi ancora copiare i dati di attivazione, prima accendilo normalmente.": "It's in Recovery or DFU mode. If you still need to copy the activation data, start it up normally first.",
    "Usa il cavo USB. Se lo schermo è nero, tieni premuti Power e Home finché si accende.": "Use the USB cable. If the screen is black, hold Power and Home until it turns on.",
    "iOS {} è acceso": "iOS {} is running", "Non c'è niente da fare. Riavvialo solo se ti serve: dovrai rimetterlo in DFU.": "There's nothing to do. Restart it only if you need to: you'll have to put it in DFU mode again.",
    "Riavvia iOS {}": "Restart iOS {}", "Avvia iOS {}": "Start iOS {}",
    "È congelato in Recovery": "Frozen in Recovery", "È normale dopo uno spegnimento. Ti guido nel DFU, poi il resto è automatico.": "This is normal after a shutdown. You'll be guided into DFU mode, then the rest is automatic.",
    "È già in DFU": "Already in DFU mode", "Puoi lasciare i tasti. Il resto è automatico.": "You can let go of the buttons. The rest is automatic.",
    "Avvio rimasto a metà": "Startup stopped halfway", "Tieni premuti Power e Home finché vedi la schermata di Recovery, poi riprova.": "Hold Power and Home until you see the Recovery screen, then try again.",
    "Inizia": "Get started", "Scopri come funziona": "See how it works", "Controlla i file": "Check files", "Rifai il downgrade…": "Downgrade again…",
    "Tutti i file sono integri.": "All files are intact.", "File mancanti o rovinati: {}": "Missing or damaged files: {}",
    // Prima di iniziare
    "Prima di iniziare": "Before you start",
    "L'iPhone viene cancellato": "Your iPhone gets erased", "Fai un backup se ti serve. I backup di iOS più recenti non si possono ripristinare su iOS 7.": "Make a backup if you need one. Backups from newer iOS versions can't be restored to iOS 7.",
    "A ogni riavvio serve il Mac": "Every restart needs the Mac", "Se si spegne o si scarica, resta in Recovery finché non lo riaccendi con Disgelo. Fino ad allora niente chiamate né sveglie.": "If it shuts down or runs out of battery, it stays in Recovery until you start it with Disgelo. Until then, no calls or alarms.",
    "All'inizio serve il jailbreak": "You need a jailbreak at first", "Una volta sola, per copiare i dati che attivano iOS 7. Ti spiego come.": "Just once, to copy the data that activates iOS 7. The app explains how.",
    "Esci da iCloud": "Sign out of iCloud", "Prima disattiva Trova il mio iPhone nelle Impostazioni.": "First turn off Find My iPhone in Settings.",
    "Non usarlo come telefono principale": "Don't use it as your main phone", "iOS 7 non riceve aggiornamenti di sicurezza e molte app non funzionano più. Il metodo non è ufficiale e non ha garanzie.": "iOS 7 gets no security updates and many apps no longer work. This method is unofficial and comes with no warranty.",
    "Si può tornare indietro": "You can go back", "In Recovery, il Finder può reinstallare iOS 12.5.8 finché Apple lo firma.": "In Recovery, Finder can reinstall iOS 12.5.8 as long as Apple signs it.",
    "Ho capito, continua": "Got it, continue",
    // Requisiti
    "Downgrade a iOS {}": "Downgrade to iOS {}", "Cancella tutto l'iPhone e reinstalla iOS {} con codice e Touch ID funzionanti.": "Erases the whole iPhone and installs iOS {} with a working passcode and Touch ID.",
    "iPhone 5s collegato": "iPhone 5s connected", "Usa un cavo USB collegato direttamente al Mac.": "Use a USB cable plugged straight into the Mac.",
    "Nessun altro iPhone o iPad collegato": "No other iPhone or iPad connected", "Scollega l'altro dispositivo: così non può essere cancellato per errore.": "Unplug the other device so it can't be erased by mistake.",
    "Dati di attivazione salvati": "Activation data saved", "Questo iPhone non è attivato. Completa prima la configurazione iniziale.": "This iPhone isn't activated. Finish its initial setup first.",
    "Servono per attivare iOS 7. Si copiano una volta sola dall'iPhone con jailbreak.": "Needed to activate iOS 7. Copied just once from the jailbroken iPhone.",
    "IPSW personalizzato già pronto": "Custom IPSW already prepared", "IPSW di iOS {} e 12.5.8": "iOS {} and 12.5.8 IPSWs", "Circa 4,5 GB, direttamente da Apple. Se li hai gia, scegli i due file da qualsiasi cartella.": "About 4.5 GB, straight from Apple. If you already have them, pick the two files from any folder.",
    "Spazio libero sul Mac": "Free space on the Mac", "{} GB liberi sul Mac": "{} GB free on the Mac", "Libera spazio sul disco.": "Free up some disk space.",
    "Mac carico o collegato alla corrente": "Mac charged or plugged in", "Collega l'alimentatore: il Mac non deve spegnersi durante il ripristino.": "Plug in the charger: the Mac must not shut down during the restore.",
    "Un componente gratuito di Apple, necessario ad alcuni strumenti.": "A free Apple component that some tools need.",
    "Modello non supportato": "Unsupported model", "Disgelo funziona solo con l'iPhone 5s: iPhone6,1 (GSM) e iPhone6,2 (Global).": "Disgelo only works with the iPhone 5s: iPhone6,1 (GSM) and iPhone6,2 (Global).",
    "Copia…": "Copy…", "Scarica": "Download", "Li ho già…": "I have them…", "Installa…": "Install…", "Prepara": "Prepare",
    "Scegli i due IPSW, o la cartella che li contiene": "Choose the two IPSWs, or the folder containing them", "Non ho trovato i due IPSW": "Couldn't find the two IPSWs", "Non trovo i due IPSW. Usa Li ho gia per sceglierli da qualsiasi cartella, oppure falli scaricare all'app.": "Can't find the two IPSWs. Use I already have them to pick them from any folder, or let the app download them.", "Servono, con questi nomi:\n{}": "You need these files, with these names:\n{}",
    // Dati di attivazione
    "Dati di attivazione": "Activation data", "iOS 7 non riesce più ad attivarsi da solo. Copio dall'iPhone i dati che ha già.": "iOS 7 can no longer activate on its own. The app copies the data your iPhone already has.",
    "Con l'iPhone attivato, fai il jailbreak alla versione di iOS che c'è adesso.": "With the iPhone activated, jailbreak the iOS version it has now.",
    "Installa OpenSSH da Cydia o Sileo. Con checkra1n non serve: è già incluso.": "Install OpenSSH from Cydia or Sileo. Not needed with checkra1n: it's already included.",
    "Collega l'iPhone acceso e sbloccato, poi scrivi la password di root. Se non l'hai mai cambiata è “alpine”.": "Connect the iPhone, turned on and unlocked, then type the root password. If you never changed it, it's “alpine”.",
    "Password di root": "Root password", "Ora non vedo l'iPhone acceso. Collegalo e sbloccalo.": "The iPhone isn't showing up as turned on. Connect it and unlock it.",
    "Copia i dati": "Copy data", "Guida al jailbreak": "Jailbreak guide", "Copio i dati": "Copying data", "Leggo i dati di attivazione dall'iPhone": "Reading activation data from the iPhone",
    "Bastano pochi secondi. Tieni l'iPhone sbloccato e collegato. Non viene modificato niente.": "This takes a few seconds. Keep the iPhone unlocked and connected. Nothing is changed on it.",
    "L'iPhone non risulta attivato: non ci sono dati di attivazione da salvare.": "This iPhone isn't activated: there's no activation data to save.",
    "Puoi fare il downgrade lo stesso, ma senza questi dati iOS 7 si fermerà alla schermata di attivazione; se l'iPhone è bloccato su iCloud resterà bloccato. Procedi solo se l'iPhone è legalmente tuo.": "You can still downgrade, but without this data iOS 7 will stop at the activation screen; if the iPhone is iCloud-locked it stays locked. Only proceed if the iPhone is legally yours.",
    "Procedi senza attivazione": "Proceed without activation",
    "Downgrade senza dati di attivazione (scelto)": "Downgrade without activation data (chosen)",
    "Procedi senza questi dati": "Proceed without this data",
    "Procedere senza copiare i dati di attivazione?": "Proceed without copying the activation data?",
    "Installa il jailbreak (Cydia)": "Install the jailbreak (Cydia)",
    "Mette Cydia nell'IPSW con l'untether di evasi0n7. Facoltativo.": "Adds Cydia to the IPSW with the evasi0n7 untether. Optional.",
    "Versione di iOS da installare": "iOS version to install",
    "Il 7.0.6 è l'ultima versione a 32 bit; tieni il 7.0 per confronto.": "7.0.6 is the last 32-bit version; keep 7.0 for comparison.",
    // Scaricamento e preparazione
    "Scarico iOS da Apple": "Downloading iOS from Apple", "File {} di {}": "File {} of {}", "Controllo file {} di {}": "Checking file {} of {}",
    "Sono circa 4,5 GB. Se interrompi, la prossima volta riprende da qui.": "It's about 4.5 GB. If you stop, it picks up from here next time.", "Interrompi": "Stop",
    "Preparo il downgrade": "Preparing the downgrade", "L'iPhone non viene toccato. Prima di cancellare qualcosa ti chiedo conferma.": "Your iPhone isn't touched. Nothing is erased until you confirm.",
    "Controllo i file dell'app": "Checking the app's files", "Prendo i file originali di Apple": "Getting Apple's original files", "Chiedo ad Apple la firma di iOS 12.5.8": "Asking Apple to sign iOS 12.5.8",
    "Preparo i file di avvio di iOS {}": "Preparing the iOS {} boot files", "Preparo i file per entrare nel ripristino": "Preparing the files that start the restore",
    "Controllo l'IPSW già pronto": "Checking the prepared IPSW", "Controllo gli IPSW originali": "Checking the original IPSWs", "Estraggo iOS {}": "Extracting iOS {}", "Estraggo iOS 12.5.8": "Extracting iOS 12.5.8",
    "Modifico i caricatori e il kernel di ripristino": "Patching the bootloaders and restore kernel", "Decifro il sistema di iOS {}": "Decrypting the iOS {} system", "Inserisco i dati di attivazione": "Adding the activation data",
    "Installo il jailbreak (Cydia)": "Installing the jailbreak (Cydia)", "Procedo senza dati di attivazione": "Proceeding without activation data",
    "Ricompongo il sistema": "Rebuilding the system", "Creo l'IPSW personalizzato": "Creating the custom IPSW", "Calcolo l'impronta dell'IPSW": "Computing the IPSW checksum", "Fatto": "Done",
    // Conferma e ripristino
    "Tutto pronto": "All set", "Da qui in poi l'iPhone viene cancellato: foto, app, impostazioni e jailbreak. Non si può annullare.": "From here on the iPhone gets erased: photos, apps, settings and jailbreak. This can't be undone.",
    "Ci vogliono circa 10 minuti. Tieni il cavo collegato e il Mac aperto.": "It takes about 10 minutes. Keep the cable connected and the Mac open.",
    "Cancella e installa iOS {}": "Erase and install iOS {}", "Non ora": "Not now", "Cancellare tutto l'iPhone 5s?": "Erase the whole iPhone 5s?",
    "Verrà installato iOS {}. I dati che contiene adesso non si possono recuperare.": "iOS {} will be installed. The data on it now can't be recovered.", "Cancella e installa": "Erase and Install",
    "Installo iOS {}": "Installing iOS {}", "Non staccare il cavo e non chiudere il Mac. L'iPhone può riavviarsi e mostrare del testo: è normale.": "Don't unplug the cable or close the Mac. The iPhone may restart and show some text: that's normal.",
    "Nessuna novità da {} minuti. Aspetta ancora: se superi i 15, copia il Registro prima di uscire.": "No news for {} minutes. Keep waiting: if it goes past 15, copy the Log before quitting.",
    "Collego il ripristino": "Connecting to the restore", "Ho ricevuto la firma di Apple": "Apple's signature received", "Carico il sistema di ripristino": "Loading the restore system",
    "L'iPhone si sta riavviando nel ripristino": "The iPhone is restarting into restore mode", "Ripristino iniziato": "Restore started", "Scrivo il firmware": "Writing the firmware", "Preparo la memoria": "Preparing the storage",
    "Copio iOS {}": "Copying iOS {}", "Controllo la copia": "Verifying the copy", "Installo il kernel": "Installing the kernel", "Aggiorno il modem": "Updating the modem", "Creo le chiavi del SEP": "Creating the SEP keys", "Ultimi ritocchi": "Finishing touches",
    "iOS {} è installato": "iOS {} is installed", "Aspetto che l'iPhone torni in Recovery.": "Waiting for the iPhone to return to Recovery.",
    "Ora accendilo. Ti guido di nuovo nel DFU, come farai a ogni riavvio.": "Now start it up. You'll be guided into DFU mode again, as you'll do at every restart.", "Più tardi": "Later",
    // DFU
    "Prepara le dita": "Get your fingers ready", "Fra poco terrai premuti insieme due tasti: Power, sul bordo in alto, e Home, quello rotondo sotto lo schermo. Un suono ti dirà quando iniziare.": "Soon you'll hold two buttons together: Power, on the top edge, and Home, the round one below the screen. A sound will tell you when to start.",
    "Tieni premuti Power e Home": "Hold Power and Home", "Continua anche quando lo schermo si spegne. Al prossimo suono lascerai solo Power.": "Keep holding even when the screen turns off. At the next sound, let go of Power only.",
    "Lascia Power, tieni Home": "Release Power, hold Home", "Non lasciare Home finché non te lo dico. Lo schermo resta nero: è giusto così.": "Don't let go of Home until the app says so. The screen stays black: that's how it should be.",
    // Avvio
    "Si sta sciogliendo": "Thawing", "Controllo i file di avvio.": "Checking the boot files.", "Sull'iPhone scorre del testo bianco: è normale, può volerci qualche minuto.": "White text scrolls on the iPhone: that's normal, it can take a few minutes.",
    "Puoi lasciare i tasti. Non staccare il cavo.": "You can let go of the buttons. Don't unplug the cable.",
    "Modalità DFU": "DFU mode", "Sblocco con checkm8": "Unlocking with checkm8", "Primo caricatore (iBSS)": "First bootloader (iBSS)", "Secondo caricatore (iBEC)": "Second bootloader (iBEC)", "Kernel con SEP bridge": "Kernel with SEP bridge", "Accensione di iOS": "Starting iOS",
    "Bentornato su iOS {}": "Welcome back to iOS {}", "Quasi fatto": "Almost there", "Il primo sblocco vuole il codice, poi torna anche il Touch ID. Se l'iPhone si spegne, riapri Disgelo.": "The first unlock needs the passcode, then Touch ID works again too. If the iPhone shuts down, open Disgelo again.",
    "I file sono stati inviati, ma il Mac non vede ancora iOS. Guarda lo schermo dell'iPhone: potrebbe servire lo sblocco.": "The files were sent, but the Mac can't see iOS yet. Check the iPhone's screen: it may need to be unlocked.",
    // Errori
    "Downgrade non riuscito": "Downgrade failed", "Non è partito": "It didn't start", "iOS 7 è ancora sull'iPhone: non serve rifare il restore.": "iOS 7 is still on the iPhone: there's no need to restore again.",
    "L'iPhone è stato cancellato solo in parte e non si avvia. Rimettilo in DFU e rifai il ripristino: non è rovinato.": "The iPhone was only partly erased and won't start. Put it back in DFU mode and restore again: it isn't damaged.",
    "Il ripristino non era ancora iniziato: sull'iPhone non è stato cancellato niente.": "The restore hadn't started yet: nothing on the iPhone was erased.",
    "Non vedo l'iPhone 5s. Controlla il cavo e riprova.": "Can't find the iPhone 5s. Check the cable and try again.",
    "File rovinati nell'app: {}. Scarica di nuovo Disgelo.": "Damaged files in the app: {}. Download Disgelo again.", "Mancano i file di avvio di questo iPhone, o sono rovinati: {}.": "This iPhone's boot files are missing or damaged: {}.",
    "L'iPhone è tornato in Recovery durante l'accensione, anche dopo {} tentativi. Riprova più tardi: se si ripete sempre, copia il registro.": "The iPhone went back to Recovery while starting up, even after {} attempts. Try again later: if it keeps happening every time, copy the log.",
    "Tornato in Recovery: riprovo (tentativo {} di {})...": "Back in Recovery: retrying (attempt {} of {})...",
    "L'iPhone si è riavviato durante lo sblocco. A volte succede: riprova. Se si ripete, chiudi i programmi che usano l'USB o cambia porta.": "The iPhone restarted during the unlock. It happens sometimes: try again. If it keeps happening, close programs that use USB or switch ports.",
    "checkm8 non è riuscito. Capita: riprova, magari con un'altra porta o un altro cavo USB.": "checkm8 failed. It happens: try again, perhaps with another USB port or cable.", "checkm8 non risponde. Rimetti l'iPhone in DFU e riprova.": "checkm8 isn't responding. Put the iPhone back in DFU mode and try again.",
    "È entrato in Recovery invece che in DFU. Lascia i tasti e riprova, rilasciando Power appena senti il suono.": "It entered Recovery instead of DFU. Let go of the buttons and try again, releasing Power as soon as you hear the sound.",
    "Il DFU non è partito. Lascia i tasti e riprova: Power si rilascia al suono, Home resta premuto.": "DFU mode didn't start. Let go of the buttons and try again: release Power at the sound, keep holding Home.",
    "L'iPhone è sparito dopo l'invio. Rimettilo in DFU e riprova.": "The iPhone disappeared after the transfer. Put it back in DFU mode and try again.", "Invio di {} non riuscito. Rimetti l'iPhone in DFU e riprova.": "Couldn't send {}. Put the iPhone back in DFU mode and try again.",
    "Per salvare i dati l'iPhone deve essere acceso, sbloccato e collegato.": "To save the data, the iPhone must be turned on, unlocked and connected.",
    "Lo scaricamento si è interrotto. Controlla internet e lo spazio sul disco, poi riprova: riprende da dove era arrivato.": "The download was interrupted. Check your internet and disk space, then try again: it picks up where it left off.",
    "Un file scaricato era rovinato e l'ho eliminato. Riprova.": "A downloaded file was damaged and has been deleted. Try again.",
    "Non sono riuscito a ottenere i file originali di Apple. Servono internet e gli IPSW: controllali e riprova.": "Couldn't get Apple's original files. Internet and the IPSWs are needed: check them and try again.",
    "Non sono riuscito a ottenere la firma di iOS 12.5.8. Il Registro dice se l'ha rifiutata Apple o se si è interrotto uno strumento.": "Couldn't get the iOS 12.5.8 signature. The Log says whether Apple refused it or a tool stopped.", "Lo strumento che chiede la firma si e' interrotto da solo: e' un guasto suo, non un rifiuto di Apple.": "The tool that requests the signature stopped on its own: that's a fault of its own, not a refusal from Apple.", "Lo strumento che chiede la firma e' fallito senza salvarla: il Registro dice perche'.": "The tool that requests the signature failed without saving it: the Log says why.",
    "Non sono riuscito a creare i file di avvio. Il Registro dice dove si è fermato.": "Couldn't create the boot files. The Log shows where it stopped.", "Non sono riuscito a creare l'IPSW. Il Registro dice dove si è fermato.": "Couldn't create the IPSW. The Log shows where it stopped.",
    "L'IPSW personalizzato è rovinato e non trovo quelli originali per ricrearlo.": "The custom IPSW is damaged and the original ones needed to rebuild it can't be found.", "{} è rovinato o diverso da quello provato.": "{} is damaged or differs from the tested one.",
    "Non riesco a rileggere l'IPSW appena creato.": "Can't read back the IPSW that was just created.", "È collegato un altro iPhone o iPad. Scollegalo e riprova: non rischio di cancellare quello sbagliato.": "Another iPhone or iPad is connected. Unplug it and try again, so the wrong one can't be erased.",
    "L'IPSW personalizzato non c'è più: ripeti la preparazione.": "The custom IPSW is gone: prepare it again.", "L'iPhone non è entrato nel ripristino. Rimettilo in DFU e riprova.": "The iPhone didn't enter the restore. Put it back in DFU mode and try again.",
    "Il ripristino si è interrotto.": "The restore was interrupted.", "Il ripristino si è interrotto: {}": "The restore was interrupted: {}", "Manca il file di avvio {}.": "The boot file {} is missing.",
    "Sull'iPhone non risponde nessun SSH. Controlla che il jailbreak sia attivo e che OpenSSH sia installato, poi sblocca l'iPhone e riprova.": "No SSH is responding on the iPhone. Make sure the jailbreak is active and OpenSSH is installed, then unlock the iPhone and try again.",
    "La password di root non è giusta. Se non l'hai mai cambiata è “alpine”.": "The root password is wrong. If you never changed it, it's “alpine”.",
    "Sull'iPhone manca {}. L'iPhone deve essere attivato: completa la configurazione iniziale e riprova.": "{} is missing on the iPhone. The iPhone must be activated: finish its initial setup and try again.",
    "Copia di {} non riuscita (codice {}). Tieni l'iPhone sbloccato e riprova. {}": "Couldn't copy {} (code {}). Keep the iPhone unlocked and try again. {}",
    "I dati di attivazione sono incompleti: l'iPhone non risulta attivato.": "The activation data is incomplete: the iPhone doesn't appear to be activated.", "I dati di attivazione sono incompleti: riprova il salvataggio.": "The activation data is incomplete: try saving it again.",
    "I dati di attivazione sono di un altro iPhone.": "The activation data belongs to another iPhone.",
    // Avvisi
    "Spotify è aperto nell'account “{}”": "Spotify is open in the “{}” account", "Prova ad aprire l'iPhone via USB e fa fallire lo sblocco. Passa a quell'account, chiudi Spotify e torna qui: da questo account non posso farlo.": "It tries to open the iPhone over USB and makes the unlock fail. Switch to that account, quit Spotify and come back: it can't be done from this account.",
    "Chiudere Spotify?": "Quit Spotify?", "Spotify prova ad aprire l'iPhone via USB e fa fallire lo sblocco. Potrai riaprirlo appena iOS 7 è partito.": "Spotify tries to open the iPhone over USB and makes the unlock fail. You can open it again once iOS 7 has started.",
    "Chiudi Spotify e continua": "Quit Spotify and Continue", "Continua lo stesso": "Continue Anyway", "Spotify non si è chiuso. Chiudilo a mano e riprova.": "Spotify didn't quit. Quit it yourself and try again.",
    "L'iPhone è in fase di ripristino": "The iPhone is being restored", "Se esci ora iOS resta installato a metà, l'iPhone non si avvia e dovrai ripetere il ripristino da capo.": "If you quit now, iOS stays half installed, the iPhone won't start and you'll have to restore it from scratch.",
    "Il downgrade è in corso": "The downgrade is in progress", "L'avvio è in corso": "Startup is in progress", "L'iPhone non è ancora stato cancellato. Se esci dovrai ricominciare.": "The iPhone hasn't been erased yet. If you quit, you'll have to start over.",
    "Se esci ora l'iPhone resta a metà e dovrai rimetterlo in DFU. iOS 7 non si cancella.": "If you quit now, startup stops halfway and you'll have to put the iPhone back in DFU mode. iOS 7 isn't erased.", "Continua": "Continue", "Esci lo stesso": "Quit Anyway",
    // Registro
    "@@ {}": "@@ {}", "DEMO: {}": "DEMO: {}", "ERRORE: {}": "ERROR: {}", "ERRORE nel comando: {}": "ERROR in command: {}", "manca {}": "missing {}", "Apple non firma piu' iOS 12.5.8": "Apple no longer signs iOS 12.5.8", "i file di Apple non corrispondono a quelli attesi": "Apple's files don't match the expected ones",
    "iPhone 5s trovato.": "iPhone 5s found.", "iPhone 5s trovato, con i file di avvio di iOS 7.0.6.": "iPhone 5s found, with iOS 7.0.6 boot files.", "Controllo file: {}": "File check: {}", "--- Avvio, Disgelo {}": "--- Startup, Disgelo {}", "Annullato.": "Canceled.",
    "Fermati {} processi gaster rimasti da un tentativo precedente.": "Stopped {} gaster processes left over from an earlier attempt.", "Spotify lasciato aperto in un altro account.": "Spotify left open in another account.", "Spotify chiuso.": "Spotify quit.", "Spotify lasciato aperto.": "Spotify left open.",
    "Kernel avviato: aspetto che iOS risponda.": "Kernel started: waiting for iOS to respond.", "DFU raggiunto.": "DFU mode reached.", "nessun comando viene inviato all'iPhone.": "no commands are sent to the iPhone.",
    "Downgrade senza dati di attivazione: non li inserisco nell'IPSW.": "Downgrade without activation data: not adding it to the IPSW.",
    "Procederò SENZA i dati di attivazione, come richiesto. L'iPhone dovrà attivarsi normalmente dopo il downgrade.": "Proceeding WITHOUT the activation data, as requested. The iPhone will have to activate normally after the downgrade.",
    "Copio i dati di attivazione via USB.": "Copying the activation data over USB.", "Dati di attivazione salvati e controllati.": "Activation data saved and verified.", "Scarico {} da {}": "Downloading {} from {}",
    "--- Preparazione del downgrade a iOS {}": "--- Preparing the downgrade to iOS {}", "IPSW personalizzato integro.": "Custom IPSW intact.", "Versione iOS cambiata: ricreo l'IPSW.": "iOS version changed: rebuilding the IPSW.",
    "Opzione jailbreak cambiata: ricreo l'IPSW.": "Jailbreak option changed: rebuilding the IPSW.", "L'app è cambiata: ricreo l'IPSW.": "The app has changed: rebuilding the IPSW.", "L'IPSW personalizzato è rovinato: lo ricreo.": "The custom IPSW is damaged: rebuilding it.",
    "--- Downgrade confermato": "--- Downgrade confirmed", "idevicerestore: codice {}": "idevicerestore: code {}", "Terminale non aperto: {}": "Terminal didn't open: {}",
    // Crediti
    creditiItaliano: """
    Free, unofficial app, not affiliated with Apple. The real work is by:

    pwnerblu, for the downgrade method (Apache 2.0 license)
    Dethrider, for SEP bridge (free, not for resale)
    0x7ff, for gaster
    axi0mX, for checkm8
    the libimobiledevice project, for idevicerestore and libirecovery
    tihmstar, for tsschecker and img4tool
    iSuns9, for asr64_patcher
    the authors of img4lib, xpwn, kerneldiff, iBoot64Patcher and partialZipBrowser
    Mineek, for seprmvr64

    Full list and licenses are in LICENZE.md inside the app.
    Your data stays on this Mac, in Library/Application Support/Disgelo.
    """,
]

let creditiItaliano = """
    App non ufficiale e gratuita, non collegata ad Apple. Il lavoro vero è di:

    pwnerblu, per il metodo di downgrade (licenza Apache 2.0)
    Dethrider, per il SEP bridge (gratuito, non rivendibile)
    0x7ff, per gaster
    axi0mX, per checkm8
    progetto libimobiledevice, per idevicerestore e libirecovery
    tihmstar, per tsschecker e img4tool
    iSuns9, per asr64_patcher
    autori di img4lib, xpwn, kerneldiff, iBoot64Patcher e partialZipBrowser
    Mineek, per seprmvr64

    Elenco completo e licenze nel file LICENZE.md dentro l'app.
    I tuoi dati restano su questo Mac, in Libreria/Application Support/Disgelo.
    """
