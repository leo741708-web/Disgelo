import Foundation
import CryptoKit
import AppKit
import IOKit.ps

struct Requisito: Identifiable, Equatable { let id: String; let testo: String; let ok: Bool; let aiuto: String }

/// Traduce ciò che scrive idevicerestore in una frase e una percentuale.
struct Avanzamento {
    static let tappe: [(cerca: String, testo: String, da: Double, a: Double)] = [
        ("Received SHSH blobs", "Ho ricevuto la firma di Apple", 0.04, 0.05),
        ("Sending RestoreRamDisk", "Carico il sistema di ripristino", 0.06, 0.10),
        ("Waiting for device to enter restore mode", "L'iPhone si sta riavviando nel ripristino", 0.11, 0.11),
        ("successfully entered restore mode", "Ripristino iniziato", 0.14, 0.14),
        ("Sending NORData", "Scrivo il firmware", 0.17, 0.17),
        ("Creating partition map", "Preparo la memoria", 0.20, 0.20),
        ("Sending filesystem now", "Copio iOS 7.0", 0.24, 0.74),
        ("Verifying restore", "Controllo la copia", 0.76, 0.80),
        ("Installing kernelcache", "Installo il kernel", 0.82, 0.82),
        ("Updating baseband", "Aggiorno il modem", 0.85, 0.85),
        ("Creating system key bag", "Creo le chiavi del SEP", 0.92, 0.92),
        ("Unmounting filesystems (29)", "Ultimi ritocchi", 0.97, 0.97),
    ]
    private(set) var tappa = -1
    private(set) var valore = 0.02
    private(set) var testo = "Collego il ripristino"
    private(set) var scrittura = false, finito = false
    private(set) var errori: [String] = []

    /// Restituisce vero se la riga è solo una barra di avanzamento.
    @discardableResult mutating func leggi(_ r: String) -> Bool {
        if r.contains("successfully entered restore mode") { scrittura = true }
        if r.trimmingCharacters(in: .whitespaces) == "DONE" { finito = true; valore = 1 }
        if r.contains("ERROR") || r.contains("Unable to") { errori.append(r) }
        // Le tappe vanno solo avanti: "Unmounting" e "Resizing" compaiono anche all'inizio.
        for i in Self.tappe.indices where i > tappa && r.contains(Self.tappe[i].cerca) {
            if Self.tappe[i].cerca.hasPrefix("Unmounting"), tappa < 10 { continue }
            tappa = i; testo = Self.tappe[i].testo; valore = max(valore, Self.tappe[i].da); break
        }
        guard r.contains("%"), let p = r.split(whereSeparator: { " %]".contains($0) }).last.flatMap({ Double($0) }), (0...100).contains(p) else { return false }
        if tappa >= 0 { let t = Self.tappe[tappa]; valore = max(valore, t.da + (t.a - t.da) * p / 100) }
        return true
    }
}

extension Motore {
    /// L'IPSW di iOS 7.0 dipende dal modello: GSM (iPhone6,1) e Global (iPhone6,2) hanno file e impronte diversi.
    struct FW7 { let nome: String; let url: URL; let byte: Int64; let sha: String }
    static func fw7(_ modello: String) -> FW7 {
        modello == "iPhone6,1"
        ? FW7(nome: "iphone6,1_7.0_11a466_restore.ipsw",
              url: URL(string: "https://secure-appldnld.apple.com/iOS7/091-9500.20130918.bgy5t/iphone6,1_7.0_11a466_restore.ipsw")!,
              byte: 1_490_168_956, sha: "5b24346e050a64bf2e7abbfac6097a0f6171d51e04c1de2d415e4abc0ba68fa5")
        : FW7(nome: "iphone6,2_7.0_11a466_restore.ipsw",
              url: URL(string: "https://secure-appldnld.apple.com/iOS7/091-9498.20130918.lllkt/iphone6,2_7.0_11a466_restore.ipsw")!,
              byte: 1_489_885_263, sha: "31ba4ee6645d770e0ed48f9f632e454ef13ed599f128ca60d66a408e88076a19")
    }
    // iOS 12.5.8 è l'IPSW universale a 64 bit: identico per GSM e Global.
    static let improntaIOS12 = "65bb7235c1c8c76c951a37c76746c3e7015fdbe9f05850e1a4705103c1f00238"
    static let nomeIOS12 = "iPhone_4.0_64bit_12.5.8_16H88_Restore.ipsw"
    static let sorgenteIOS12 = URL(string: "https://updates.cdn-apple.com/2026WinterFCS/fullrestores/047-28551/FB7714DB-6E9C-4750-8012-082B09341569/iPhone_4.0_64bit_12.5.8_16H88_Restore.ipsw")!

    /// Modello dell'iPhone scelto; "iPhone6,2" (Global) come valore di sicurezza finché non ce n'è uno.
    var modello: String { bersaglio?.modello ?? "iPhone6,2" }
    var nomeIOS7: String { Self.fw7(modello).nome }
    var improntaIOS7: String { Self.fw7(modello).sha }
    var daScaricare: [(nome: String, url: URL, byte: Int64, sha: String)] {
        let f = Self.fw7(modello)
        return [(f.nome, f.url, f.byte, f.sha), (Self.nomeIOS12, Self.sorgenteIOS12, 3_017_069_797, Self.improntaIOS12)]
    }

    var ipswPronto: URL { mia.appendingPathComponent("iOS7.ipsw") }
    var ipswImpronta: URL { ipswPronto.appendingPathExtension("sha256") }
    var ipswJB: URL { ipswPronto.appendingPathExtension("jb") }
    var cantiere: URL { mia.appendingPathComponent("cantiere") }
    var attivazione: URL { mia.appendingPathComponent("attivazione") }
    /// File di Apple estratti dagli IPSW o scaricati da Apple: l'app non li contiene.
    var apple: URL { archivio.appendingPathComponent("apple") }
    var scaricati: URL { archivio.appendingPathComponent("ipsw") }
    var cartellaIPSW: URL {
        get { UserDefaults.standard.string(forKey: "cartellaIPSW").map { URL(fileURLWithPath: $0) } ?? scaricati }
        set { UserDefaults.standard.set(newValue.path, forKey: "cartellaIPSW"); aggiornaRequisiti() }
    }
    var ciSonoIPSW: Bool { [nomeIOS7, Self.nomeIOS12].allSatisfy { FileManager.default.fileExists(atPath: cartellaIPSW.appendingPathComponent($0).path) } }
    var ceIPSWPronto: Bool { [ipswPronto, ipswImpronta].allSatisfy { FileManager.default.fileExists(atPath: $0.path) } }

    nonisolated static func sha256(_ u: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: u) else { return nil }
        defer { try? h.close() }
        var s = SHA256()
        while let d = autoreleasepool(invoking: { try? h.read(upToCount: 8 << 20) }), !d.isEmpty { s.update(data: d) }
        return s.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Requisiti

    func apriDowngrade() {
        guard lavoro == nil else { return }
        falliraDowngrade = true; cancellazioneIniziata = false; verifica = nil; avviso = nil
        aggiornaRequisiti(); fase = .requisiti
        if rosetta != true, !demo {
            let u = radice.appendingPathComponent("bin/img4")
            Task { rosetta = await Task.detached { Motore.parte(u) }.value; aggiornaRequisiti() }
        }
    }

    /// Alcuni strumenti sono per Mac Intel: senza Rosetta non partono.
    nonisolated static func parte(_ u: URL) -> Bool {
        let p = Process(); p.executableURL = u; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
        do { try p.run(); p.waitUntilExit(); return p.terminationReason == .exit } catch { return false }
    }

    // MARK: Dati di attivazione

    func salvaAttivazione(password: String) {
        guard lavoro == nil, let b = bersaglio else { return }
        lancia(poi: .requisiti) {
            self.fase = .salvataggio
            if self.demo { try await self.aspetta(2); self.datiAttivazione = true; self.aggiornaRequisiti(); return }
            self.modo = await self.leggiModo()
            guard case .normale = self.modo, let u = self.noti.first(where: { $0.value.ecid == b.ecid })?.key else { throw Guasto(msg: "Per salvare i dati l'iPhone deve essere acceso, sbloccato e collegato.") }
            let dove = self.attivazione
            try FileManager.default.createDirectory(at: self.mia, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            self.scrivi("Copio i dati di attivazione via USB.")
            let log: @Sendable (String) -> Void = { s in Task { @MainActor in self.scrivi(s) } }
            do {
                try await Task.detached { try Telefono.salvaAttivazione(udid: u, password: password, dove: dove, log: log) }.value
            } catch let e as Guasto where e.nonAttivato {
                guard self.chiediProcediSenzaAttivazione() else { throw e }
                try? self.segnaAttivazioneSaltata()
                self.rileggi(); self.aggiornaRequisiti()
                self.scrivi("Procederò SENZA i dati di attivazione, come richiesto. L'iPhone dovrà attivarsi normalmente dopo il downgrade.")
                return
            }
            try? FileManager.default.removeItem(at: self.mia.appendingPathComponent("attivazione-saltata"))
            self.rileggi(); self.aggiornaRequisiti()
            self.scrivi("Dati di attivazione salvati e controllati.")
        }
    }

    /// Chiede se fare il downgrade senza i dati di attivazione (device non attivato). Non rimuove nulla dal sistema.
    func chiediProcediSenzaAttivazione() -> Bool {
        if demo { return true }
        let a = NSAlert(); a.alertStyle = .critical
        a.messageText = tr("L'iPhone non risulta attivato: non ci sono dati di attivazione da salvare.")
        a.informativeText = tr("Puoi fare il downgrade lo stesso, ma senza questi dati iOS 7 si fermerà alla schermata di attivazione; se l'iPhone è bloccato su iCloud resterà bloccato. Procedi solo se l'iPhone è legalmente tuo.")
        a.addButton(withTitle: tr("Annulla"))
        a.addButton(withTitle: tr("Procedi senza attivazione"))
        return a.runModal() == .alertSecondButtonReturn
    }

    func segnaAttivazioneSaltata() throws {
        try FileManager.default.createDirectory(at: mia, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        FileManager.default.createFile(atPath: mia.appendingPathComponent("attivazione-saltata").path, contents: Data())
        attivazioneSaltata = true
    }

    /// Salta il salvataggio dei dati di attivazione per qualunque motivo (non solo "non attivato"):
    /// es. il tester non riesce a copiarli (SSH irraggiungibile, niente jailbreak sul device sorgente, ecc.).
    /// Stessa conseguenza di chiediProcediSenzaAttivazione: iOS 7 si fermerà alla schermata di attivazione.
    func chiediSaltaAttivazioneSempre() -> Bool {
        if demo { return true }
        let a = NSAlert(); a.alertStyle = .warning
        a.messageText = tr("Procedere senza copiare i dati di attivazione?")
        a.informativeText = tr("Puoi fare il downgrade lo stesso, ma senza questi dati iOS 7 si fermerà alla schermata di attivazione; se l'iPhone è bloccato su iCloud resterà bloccato. Procedi solo se l'iPhone è legalmente tuo.")
        a.addButton(withTitle: tr("Annulla"))
        a.addButton(withTitle: tr("Procedi senza attivazione"))
        return a.runModal() == .alertSecondButtonReturn
    }

    func saltaAttivazione() {
        guard lavoro == nil, !datiAttivazione else { return }
        guard chiediSaltaAttivazioneSempre() else { return }
        try? segnaAttivazioneSaltata()
        rileggi(); aggiornaRequisiti()
        scrivi("Procederò SENZA i dati di attivazione, come richiesto. L'iPhone dovrà attivarsi normalmente dopo il downgrade.")
        fase = .requisiti
    }

    // MARK: IPSW da Apple

    func scaricaIPSW() {
        guard lavoro == nil else { return }
        if demo {
            lancia(poi: .requisiti) { for i in 1...20 { self.fase = .scarico("File \(i < 8 ? 1 : 2) di 2", Double(i) / 20); try await self.aspetta(0.15) }; self.ipswDemo = true; self.aggiornaRequisiti() }
            return
        }
        UserDefaults.standard.removeObject(forKey: "cartellaIPSW")
        lancia(poi: .requisiti) { try await self.scarica(self.daScaricare); self.aggiornaRequisiti() }
    }

    func scarica(_ elenco: [(nome: String, url: URL, byte: Int64, sha: String)]) async throws {
        let fm = FileManager.default, totale = Double(elenco.reduce(0) { $0 + $1.byte }); var fatti = 0.0
        func peso(_ u: URL) -> Int64 { ((try? fm.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? 0 }
        try fm.createDirectory(at: scaricati, withIntermediateDirectories: true)
        for (i, f) in elenco.enumerated() {
            let fine = scaricati.appendingPathComponent(f.nome), parte = fine.appendingPathExtension("parte"), voce = "File \(i + 1) di \(elenco.count)"
            fase = .scarico(voce, fatti / totale)
            if !fm.fileExists(atPath: fine.path) {
                scrivi("Scarico \(f.nome) da \(f.url.host ?? "")")
                let base = fatti
                let occhio = Task { @MainActor in while !Task.isCancelled { self.fase = .scarico(voce, min(1, (base + Double(peso(parte))) / totale)); try? await Task.sleep(for: .milliseconds(500)) } }
                defer { occhio.cancel() }
                if peso(parte) > f.byte { try fm.removeItem(at: parte) }
                if peso(parte) < f.byte {
                    // Riprende da dove si era fermato.
                    let c = await eseguiDalVivo(URL(fileURLWithPath: "/usr/bin/curl"), ["-fsSL", "--retry", "5", "--retry-delay", "3", "-C", "-", "-o", parte.path, f.url.absoluteString], cartella: scaricati) { r in Task { @MainActor in self.scrivi(r) } }
                    try Task.checkCancellation()
                    guard c == 0 else { throw Guasto(msg: "Lo scaricamento si è interrotto. Controlla internet e lo spazio sul disco, poi riprova: riprende da dove era arrivato.") }
                }
                occhio.cancel(); fase = .scarico("Controllo " + voce.lowercased(), (base + Double(f.byte)) / totale)
                guard await Task.detached(operation: { Motore.sha256(parte) }).value == f.sha else { try? fm.removeItem(at: parte); throw Guasto(msg: "Un file scaricato era rovinato e l'ho eliminato. Riprova.") }
                try Task.checkCancellation()
                try fm.moveItem(at: parte, to: fine)
            }
            fatti += Double(f.byte)
        }
    }

    private func udidMio(_ voci: [USB.Voce]) -> String? { USB.udidStorici(voci).first { noti[$0]?.ecid == bersaglio?.ecid } }

    private func altriDispositivi() -> Int {
        guard let b = bersaglio else { return 0 }
        let v = USB.apple(); return USB.altri(v, ecid: b.ecid, udid: udidMio(v))
    }

    private static func corrente() -> Bool {
        let i = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        if IOPSGetProvidingPowerSourceType(i)?.takeUnretainedValue() as String? == kIOPSACPowerValue { return true }
        for s in IOPSCopyPowerSourcesList(i).takeRetainedValue() as [CFTypeRef] {
            if let d = IOPSGetPowerSourceDescription(i, s)?.takeUnretainedValue() as? [String: Any], let c = d[kIOPSCurrentCapacityKey] as? Int { return c >= 40 }
        }
        return true
    }

    func aggiornaRequisiti() {
        if demo {
            requisiti = [Requisito(id: "iphone", testo: "iPhone 5s collegato", ok: true, aiuto: ""), Requisito(id: "altri", testo: "Nessun altro iPhone o iPad collegato", ok: true, aiuto: ""),
                         Requisito(id: "attivazione", testo: "Dati di attivazione salvati", ok: datiAttivazione || attivazioneSaltata, aiuto: "Servono per attivare iOS 7. Si copiano una volta sola dall'iPhone con jailbreak."), Requisito(id: "ipsw", testo: "IPSW di iOS 7.0 e 12.5.8", ok: ipswDemo, aiuto: "Circa 4,5 GB, direttamente da Apple."),
                         Requisito(id: "spazio", testo: "Spazio libero sul Mac", ok: true, aiuto: ""), Requisito(id: "corrente", testo: "Mac carico o collegato alla corrente", ok: true, aiuto: "")]
            return
        }
        let fm = FileManager.default, altri = altriDispositivi(), pronto = ceIPSWPronto
        let libero = (try? fm.homeDirectoryForCurrentUser.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? 0
        let serve: Int64 = pronto ? 4 : ciSonoIPSW ? 16 : 21
        let stato = noti.values.first { $0.ecid == bersaglio?.ecid }?.attivazione
        let nuovi = [
            Requisito(id: "iphone", testo: "iPhone 5s collegato", ok: bersaglio != nil && modo != .assente, aiuto: "Usa un cavo USB collegato direttamente al Mac."),
            Requisito(id: "altri", testo: "Nessun altro iPhone o iPad collegato", ok: altri == 0, aiuto: "Scollega l'altro dispositivo: così non può essere cancellato per errore."),
            Requisito(id: "attivazione", testo: attivazioneSaltata && !datiAttivazione ? "Downgrade senza dati di attivazione (scelto)" : "Dati di attivazione salvati", ok: datiAttivazione || attivazioneSaltata, aiuto: stato == "Unactivated" ? "Questo iPhone non è attivato. Completa prima la configurazione iniziale." : "Servono per attivare iOS 7. Si copiano una volta sola dall'iPhone con jailbreak."),
            Requisito(id: "ipsw", testo: pronto ? "IPSW personalizzato già pronto" : "IPSW di iOS 7.0 e 12.5.8", ok: pronto || ciSonoIPSW, aiuto: "Circa 4,5 GB, direttamente da Apple."),
            Requisito(id: "spazio", testo: "\(serve) GB liberi sul Mac", ok: libero > serve << 30, aiuto: "Libera spazio sul disco."),
            Requisito(id: "corrente", testo: "Mac carico o collegato alla corrente", ok: Self.corrente(), aiuto: "Collega l'alimentatore: il Mac non deve spegnersi durante il ripristino."),
        ] + (rosetta == false ? [Requisito(id: "rosetta", testo: "Rosetta", ok: false, aiuto: "Un componente gratuito di Apple, necessario ad alcuni strumenti.")] : [])
        if nuovi != requisiti { requisiti = nuovi }
    }
    var tuttoPronto: Bool { !requisiti.isEmpty && requisiti.allSatisfy(\.ok) }

    // MARK: Preparazione (non tocca l'iPhone)

    func preparaDowngrade() {
        guard lavoro == nil else { return }
        aggiornaRequisiti()
        guard tuttoPronto, demo || rosetta != nil else { return }
        preparato = false
        scrivi("--- Preparazione del downgrade a iOS 7.0")
        lancia(poi: .conferma) { if self.demo { try await self.preparazioneDemo() } else { try await self.preparazione() }; self.preparato = true }
    }

    private func script(_ a: [String], errore: String) async throws {
        let c = await eseguiDalVivo(radice.appendingPathComponent("prepara.sh"), a, cartella: mia) { r in
            Task { @MainActor in
                if r.hasPrefix("@@ ") { if r != "@@ Fatto", case .preparazione = self.fase { self.fase = .preparazione(String(r.dropFirst(3))) } }
                if !r.hasPrefix("0x"), !r.hasPrefix("run ") { self.scrivi(r) }
            }
        }
        try Task.checkCancellation()
        guard c == 0 else { throw Guasto(msg: errore) }
    }

    private func preparazione() async throws {
        guard let b = bersaglio else { throw Guasto(msg: "Non vedo l'iPhone 5s. Controlla il cavo e riprova.") }
        let fm = FileManager.default, r = radice
        fase = .preparazione("Controllo i file dell'app")
        try fm.createDirectory(at: mia, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let rotti = await Task.detached { Motore.controllaFile(r) }.value
        guard rotti.isEmpty else { throw Guasto(msg: "File rovinati nell'app: \(rotti.joined(separator: ", ")). Scarica di nuovo Disgelo.") }

        // Resti di una preparazione interrotta.
        let resti = URL(fileURLWithPath: ipswPronto.path + ".lavoro")
        defer { try? fm.removeItem(at: resti) }
        for u in [cantiere, resti] where fm.fileExists(atPath: u.path) { try fm.removeItem(at: u) }
        try fm.createDirectory(at: cantiere, withIntermediateDirectories: true)

        if !attivazioneSaltata { try Telefono.controlla(attivazione, udid: noti.first { $0.value.ecid == b.ecid }?.key) }
        else { scrivi("Downgrade senza dati di attivazione: non li inserisco nell'IPSW.") }
        let u7 = cartellaIPSW.appendingPathComponent(nomeIOS7), u12 = cartellaIPSW.appendingPathComponent(Self.nomeIOS12)
        try await script(["sorgenti", radice.path, b.modello, u7.path, apple.path], errore: "Non sono riuscito a ottenere i file originali di Apple. Servono internet e gli IPSW: controllali e riprova.")

        fase = .preparazione("Chiedo ad Apple la firma di iOS 12.5.8")
        try await script(["firma", radice.path, b.modello, b.ecidHex, cantiere.path], errore: "Apple non ha dato la firma di iOS 12.5.8. Controlla la connessione; se non lo firma più, il downgrade non è possibile.")
        try await script(["avvio", radice.path, b.modello, cantiere.appendingPathComponent("im4m").path, cantiere.path, apple.path], errore: "Non sono riuscito a creare i file di avvio. Il Registro dice dove si è fermato.")

        let jbOra = jailbreak ? "1" : "0"
        if ceIPSWPronto {
            fase = .preparazione("Controllo l'IPSW già pronto")
            let u = ipswPronto, att = (try? String(contentsOf: ipswImpronta, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
            let jbSalvato = (try? String(contentsOf: ipswJB, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "0"
            if jbSalvato == jbOra, await Task.detached(operation: { Motore.sha256(u) }).value == att { scrivi("IPSW personalizzato integro."); return }
            try Task.checkCancellation()
            scrivi(jbSalvato != jbOra ? "Opzione jailbreak cambiata: ricreo l'IPSW." : "L'IPSW personalizzato è rovinato: lo ricreo.")
            try? fm.removeItem(at: ipswImpronta)
            guard ciSonoIPSW else { throw Guasto(msg: "L'IPSW personalizzato è rovinato e non trovo quelli originali per ricrearlo.") }
        }
        fase = .preparazione("Controllo gli IPSW originali")
        async let h7 = Task.detached { Motore.sha256(u7) }.value
        async let h12 = Task.detached { Motore.sha256(u12) }.value
        guard await h7 == improntaIOS7 else { throw Guasto(msg: "\(nomeIOS7) è rovinato o diverso da quello provato.") }
        guard await h12 == Self.improntaIOS12 else { throw Guasto(msg: "\(Self.nomeIOS12) è rovinato o diverso da quello provato.") }
        try Task.checkCancellation()
        try? fm.removeItem(at: ipswPronto)
        try await script(["ipsw", radice.path, b.modello, u7.path, u12.path, ipswPronto.path, attivazione.path, jbOra], errore: "Non sono riuscito a creare l'IPSW. Il Registro dice dove si è fermato.")
        fase = .preparazione("Calcolo l'impronta dell'IPSW")
        let u = ipswPronto
        guard let h = await Task.detached(operation: { Motore.sha256(u) }).value else { throw Guasto(msg: "Non riesco a rileggere l'IPSW appena creato.") }
        try h.write(to: ipswImpronta, atomically: true, encoding: .utf8)
        try? jbOra.write(to: ipswJB, atomically: true, encoding: .utf8)
    }

    // MARK: Ripristino (cancella l'iPhone)

    func ripristina() {
        guard lavoro == nil, fase == .conferma, demo || liberaUSB() else { return }
        cancellazioneIniziata = false; fermoDaMinuti = 0
        scrivi("--- Downgrade confermato")
        lancia(poi: .ripristinato) { if self.demo { try await self.ripristinoDemo() } else { try await self.ripristino() } }
    }

    private func soloLui() throws {
        guard altriDispositivi() == 0 else { throw Guasto(msg: "È collegato un altro iPhone o iPad. Scollegalo e riprova: non rischio di cancellare quello sbagliato.") }
    }

    private func ripristino() async throws {
        guard let b = bersaglio else { throw Guasto(msg: "Non vedo l'iPhone 5s. Controlla il cavo e riprova.") }
        modo = await leggiModo()
        try soloLui()
        guard ceIPSWPronto else { throw Guasto(msg: "L'IPSW personalizzato non c'è più: ripeti la preparazione.") }
        try await sblocca(b)
        try soloLui()

        fase = .restore("Collego il ripristino", 0.01)
        try await invia(cantiere.appendingPathComponent("iBSS-restore.img4"), b)
        try await aspetta(5); try await presente(b)
        try await invia(cantiere.appendingPathComponent("iBEC-restore.img4"), b)
        try await aspetta(5)
        guard try await attendi(20, { await self.leggiModo() == .recovery }) else {
            throw Guasto(msg: "L'iPhone non è entrato nel ripristino. Rimettilo in DFU e riprova.")
        }
        try await aspetta(5)
        try soloLui()

        let stato = StatoRestore()
        let guardia = Task { @MainActor in
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(5)); let m = Int(-stato.ultimo.timeIntervalSinceNow / 60); if m != fermoDaMinuti { fermoDaMinuti = m } }
        }
        defer { guardia.cancel(); fermoDaMinuti = 0 }
        scrivi("idevicerestore -i \(b.ecidHex) -e -y \(ipswPronto.lastPathComponent)")
        // L'ECID è obbligatorio: senza, idevicerestore prende il primo dispositivo che trova.
        let c = await eseguiDalVivo(radice.appendingPathComponent("bin/idevicerestore"), ["-i", b.ecidHex, "-e", "-y", ipswPronto.path], cartella: cantiere) { r in
            let (barra, a) = stato.leggi(r)
            Task { @MainActor in
                if !barra { self.scrivi(r) }
                if a.scrittura { self.cancellazioneIniziata = true }
                if case .restore(_, let v) = self.fase, a.valore >= v { self.fase = .restore(a.testo, a.valore) }
            }
        }
        let fine = stato.adesso
        if fine.scrittura { cancellazioneIniziata = true }
        guard c == 0, fine.finito else {
            scrivi("idevicerestore: codice \(c)")
            throw Guasto(msg: "Il ripristino si è interrotto" + (fine.errori.last.map { ": \($0.prefix(160))" } ?? "."))
        }
        try promuovi(b)
    }

    /// I nuovi file di avvio prendono il posto dei vecchi solo a ripristino riuscito.
    func promuovi(_ b: Bersaglio) throws {
        let fm = FileManager.default, nuovo = mia.appendingPathComponent("avvio.nuovo")
        try? fm.removeItem(at: nuovo)
        try fm.copyItem(at: cantiere.appendingPathComponent("boot"), to: nuovo)
        let righe = try ["iBSS", "iBEC", "DeviceTree", "Kernelcache"].map { n -> String in
            guard let h = Motore.sha256(nuovo.appendingPathComponent(n + ".img4")) else { throw Guasto(msg: "Manca il file di avvio \(n).") }
            return "\(h)  \(n).img4"
        }
        try (righe.joined(separator: "\n") + "\n").write(to: nuovo.appendingPathComponent("impronte.txt"), atomically: true, encoding: .utf8)
        try? fm.removeItem(at: b.cartella)
        try fm.moveItem(at: nuovo, to: b.cartella)
        rileggi()
    }

    // MARK: Demo

    private func preparazioneDemo() async throws {
        for p in ["Chiedo ad Apple la firma di iOS 12.5.8", "Preparo i file di avvio di iOS 7.0", "Creo l'IPSW personalizzato"] {
            fase = .preparazione(p); scrivi("DEMO: " + p); try await aspetta(1.5)
        }
    }
    private func ripristinoDemo() async throws {
        fase = .guida(.entrambi(10)); try await aspetta(1); fase = .lavoro(.pwn); try await aspetta(1)
        for t in Avanzamento.tappe { fase = .restore(t.testo, t.da); try await aspetta(0.5) }
        modo = .recovery; avviabile = true
    }
}

final class StatoRestore: @unchecked Sendable {
    private let l = NSLock(); private var a = Avanzamento(); private var u = Date()
    func leggi(_ r: String) -> (Bool, Avanzamento) { l.lock(); defer { l.unlock() }; u = Date(); return (a.leggi(r), a) }
    var adesso: Avanzamento { l.lock(); defer { l.unlock() }; return a }
    var ultimo: Date { l.lock(); defer { l.unlock() }; return u }
}
