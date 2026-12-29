import Foundation
import IOKit
import CryptoKit

// Date().formatted(...) richiede macOS 12: su Catalina servono questi formattatori.
private let oraStandard: DateFormatter = { let f = DateFormatter(); f.dateStyle = .none; f.timeStyle = .medium; return f }()
private let dataNumerica: DateFormatter = { let f = DateFormatter(); f.dateStyle = .short; f.timeStyle = .none; return f }()
import AppKit

// MARK: - Dispositivo

enum Modo: Equatable {
    case assente, normale(ios: String), recovery, dfu(pwned: Bool), altro(String)
}

struct Bersaglio {
    let ecid: UInt64, modello: String, versione: String, cartella: URL
    var ecidHex: String { "0x" + String(ecid, radix: 16) }
}

/// Legge le porte USB dal registro di sistema: non apre e non disturba nessun dispositivo.
enum USB {
    struct Voce { let pid: Int; let seriale: String }

    #if PROVA
    nonisolated(unsafe) static var finta: () -> [Voce] = { [] }
    static func apple() -> [Voce] { finta() }
    #else
    static func apple() -> [Voce] {
        var it: io_iterator_t = 0
        // kIOMainPortDefault esiste da macOS 12; prima si chiamava kIOMasterPortDefault (stesso valore).
        let porta: mach_port_t; if #available(macOS 12.0, *) { porta = kIOMainPortDefault } else { porta = kIOMasterPortDefault }
        guard IOServiceGetMatchingServices(porta, IOServiceMatching("IOUSBHostDevice"), &it) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(it) }
        var out: [Voce] = []
        while case let s = IOIteratorNext(it), s != 0 {
            defer { IOObjectRelease(s) }
            func p(_ k: String) -> Any? { IORegistryEntryCreateCFProperty(s, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() }
            guard (p("idVendor") as? Int) == 0x5AC, let pid = p("idProduct") as? Int else { continue }
            let sn = (p("USB Serial Number") as? String) ?? (p("kUSBSerialNumberString") as? String) ?? ""
            out.append(Voce(pid: pid, seriale: sn.trimmingCharacters(in: CharacterSet(charactersIn: "\0 "))))
        }
        return out
    }
    #endif

    /// Altri iPhone, iPad o iPod collegati, in qualsiasi modalità: durante un restore non devono esserci.
    static func altri(_ voci: [Voce], ecid atteso: UInt64, udid: String?) -> Int {
        voci.filter { v in
            switch v.pid {
            case 0x1222, 0x1227, 0x1280...0x1283: return ecid(v.seriale) != atteso
            case 0x1290...0x12AF: return v.seriale != udid
            default: return false
            }
        }.count
    }

    /// iPhone 5s Global (n53) in DFU o Recovery: chip A7 e scheda 02. La scheda 00 è il modello GSM (n51).
    static func scheda(_ seriale: String) -> String? {
        guard seriale.contains("CPID:8960"), let r = seriale.range(of: "BDID:") else { return nil }
        return ["02": "iPhone6,2", "00": "iPhone6,1"][String(seriale[r.upperBound...].prefix { $0.isHexDigit })]
    }

    static func ecid(_ seriale: String) -> UInt64? {
        guard let r = seriale.range(of: "ECID:") else { return nil }
        return UInt64(seriale[r.upperBound...].prefix { $0.isHexDigit }, radix: 16)
    }

    /// Traduce le voci USB nello stato del solo iPhone per cui esistono i file di avvio.
    static func modoAvvio(_ voci: [Voce], ecid atteso: UInt64) -> Modo? {
        for v in voci where ecid(v.seriale) == atteso {
            switch v.pid {
            case 0x1227:
                // Il DFU vero è quello della bootrom A7; un iBSS già caricato non va bene per ricominciare.
                return v.seriale.contains("iBoot-1704") ? .dfu(pwned: v.seriale.contains("PWND")) : .altro("iBSS")
            case 0x1280...0x1283: return .recovery
            default: break
            }
        }
        return nil
    }

    /// Gli iPhone di quell'epoca hanno un UDID di 40 cifre: quelli recenti vengono ignorati del tutto.
    static func udidStorici(_ voci: [Voce]) -> [String] {
        voci.map(\.seriale).filter { $0.count == 40 && $0.allSatisfy(\.isHexDigit) }
    }
}

// MARK: - Processi

struct Esito { let codice: Int32; let testo: String; let scaduto: Bool }

final class Accumulo: @unchecked Sendable {
    private let l = NSLock(); private var d = Data(); private var scad = false
    func aggiungi(_ x: Data) { l.lock(); d.append(x); l.unlock() }
    func scade() { l.lock(); scad = true; l.unlock() }
    var testo: String { l.lock(); defer { l.unlock() }; return String(decoding: d, as: UTF8.self) }
    var scaduto: Bool { l.lock(); defer { l.unlock() }; return scad }
    private var n: Int32 = 0
    var numero: Int32 { get { l.lock(); defer { l.unlock() }; return n } set { l.lock(); n = newValue; l.unlock() } }
}

/// I processi lanciati dall'app: se si esce vanno fermati, altrimenti si contendono l'iPhone al tentativo dopo.
enum Figli {
    private static let l = NSLock()
    nonisolated(unsafe) private static var vivi: Set<Int32> = []
    static func nato(_ p: Int32) { l.lock(); vivi.insert(p); l.unlock() }
    static func finito(_ p: Int32) { l.lock(); vivi.remove(p); l.unlock() }
    static func fermaTutti() { l.lock(); let v = vivi; vivi = []; l.unlock(); v.forEach(fermaAlbero) }

    /// Ferma un processo e tutti i suoi discendenti.
    static func fermaAlbero(_ p: Int32) {
        let tutti = processi(); var via = [p], i = 0
        while i < via.count { via += tutti.filter { $0.padre == UInt32(via[i]) }.map(\.pid); i += 1 }
        via.forEach { kill($0, SIGKILL) }
    }

    /// Tutti i processi dell'utente: pid, padre e percorso dell'eseguibile (vuoto se il file non c'è più), nome breve.
    static func processi() -> [(pid: Int32, padre: UInt32, percorso: String, nome: String)] {
        var pid = [Int32](repeating: 0, count: 8192)
        let n = proc_listallpids(&pid, Int32(pid.count * 4))
        guard n > 0 else { return [] }
        return pid.prefix(Int(n)).compactMap { p in
            var i = proc_bsdinfo(); let dim = Int32(MemoryLayout<proc_bsdinfo>.size)
            guard p > 1, proc_pidinfo(p, PROC_PIDTBSDINFO, 0, &i, dim) == dim, i.pbi_uid == getuid() else { return nil }
            var b = [CChar](repeating: 0, count: 4096)
            let per = proc_pidpath(p, &b, 4096) > 0 ? String(cString: b) : ""
            let c = withUnsafeBytes(of: i.pbi_comm) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
            return (p, i.pbi_ppid, per, c)
        }
    }

    /// Cerca un eseguibile in tutti gli account collegati al Mac: anche un'app di un altro utente può occupare l'USB.
    static func aperti(_ fine: String) -> [(pid: Int32, uid: uid_t, utente: String)] {
        var pid = [Int32](repeating: 0, count: 8192)
        let n = proc_listallpids(&pid, Int32(pid.count * 4))
        guard n > 0 else { return [] }
        return pid.prefix(Int(n)).compactMap { p in
            var b = [CChar](repeating: 0, count: 4096)
            guard p > 1, proc_pidpath(p, &b, 4096) > 0, String(cString: b).hasSuffix(fine) else { return nil }
            var i = proc_bsdshortinfo(); let dim = Int32(MemoryLayout<proc_bsdshortinfo>.size)
            guard proc_pidinfo(p, PROC_PIDT_SHORTBSDINFO, 0, &i, dim) == dim else { return nil }
            return (p, i.pbsi_uid, getpwuid(i.pbsi_uid).map { String(cString: $0.pointee.pw_name) } ?? "\(i.pbsi_uid)")
        }
    }

    /// Ferma quelli rimasti senza padre con quel nome e, se dato, quelli avviati da quell'eseguibile.
    @discardableResult static func fermaResti(_ nome: String, eseguibile: String? = nil) -> Int {
        processi().filter { ($0.nome == nome && $0.padre == 1) || (eseguibile != nil && $0.percorso == eseguibile) }
            .filter { kill($0.pid, SIGKILL) == 0 }.count
    }
}

/// Come `esegui`, ma con un terminale virtuale: il programma scrive riga per riga, come in Terminale.
func eseguiDalVivo(_ exe: URL, _ arg: [String], cartella: URL, riga: @escaping @Sendable (String) -> Void) async -> Int32 {
    let pid = Accumulo()
    return await withTaskCancellationHandler {
        await withCheckedContinuation { c in
            DispatchQueue.global(qos: .userInitiated).async {
                var m: Int32 = -1, s: Int32 = -1
                guard openpty(&m, &s, nil, nil, nil) == 0 else { c.resume(returning: -1); return }
                _ = fcntl(m, F_SETFD, FD_CLOEXEC)
                let p = Process(), fs = FileHandle(fileDescriptor: s, closeOnDealloc: false)
                p.executableURL = exe; p.arguments = arg; p.currentDirectoryURL = cartella
                p.standardOutput = fs; p.standardError = fs; p.standardInput = FileHandle.nullDevice
                do { try p.run() } catch { close(m); close(s); riga("ERRORE: \(error.localizedDescription)"); c.resume(returning: -1); return }
                close(s); Figli.nato(p.processIdentifier); pid.numero = p.processIdentifier
                if pid.scaduto { Figli.fermaAlbero(p.processIdentifier) }
                var resto = [UInt8](), b = [UInt8](repeating: 0, count: 8192)
                while true {
                    let n = read(m, &b, b.count)
                    if n < 0 && errno == EINTR { continue }
                    if n <= 0 { break }
                    for x in b[0..<n] {
                        if x == 10 || x == 13 { if !resto.isEmpty { riga(String(decoding: resto, as: UTF8.self)); resto = [] } } else { resto.append(x) }
                    }
                }
                if !resto.isEmpty { riga(String(decoding: resto, as: UTF8.self)) }
                p.waitUntilExit(); close(m); Figli.finito(p.processIdentifier)
                c.resume(returning: p.terminationReason == .exit ? p.terminationStatus : -Int32(p.terminationStatus))
            }
        }
    } onCancel: { pid.scade(); if pid.numero > 0 { Figli.fermaAlbero(pid.numero) } }
}

func esegui(_ exe: URL, _ arg: [String], limite: Double, interrompi: (@Sendable () -> Bool)? = nil) async -> Esito {
    await withCheckedContinuation { c in
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process(), tubo = Pipe(), acc = Accumulo()
            p.executableURL = exe; p.arguments = arg
            p.standardOutput = tubo; p.standardError = tubo; p.standardInput = FileHandle.nullDevice
            do { try p.run() } catch {
                c.resume(returning: Esito(codice: -1, testo: error.localizedDescription, scaduto: false)); return
            }
            let pid = p.processIdentifier
            Figli.nato(pid)
            if let interrompi {
                DispatchQueue.global().async {
                    while p.isRunning { if interrompi() { p.terminate(); break }; usleep(400_000) }
                }
            }
            let t = DispatchWorkItem {
                guard p.isRunning else { return }
                acc.scade(); p.terminate()
                DispatchQueue.global().asyncAfter(deadline: .now() + 2) { if p.isRunning { kill(p.processIdentifier, SIGKILL) } }
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + limite, execute: t)
            while case let x = tubo.fileHandleForReading.availableData, !x.isEmpty { acc.aggiungi(x) }
            p.waitUntilExit(); t.cancel(); Figli.finito(pid)
            c.resume(returning: Esito(codice: p.terminationStatus, testo: acc.testo, scaduto: acc.scaduto))
        }
    }
}

// MARK: - Motore

enum Passo: Int, CaseIterable {
    case dfu, pwn, ibss, ibec, albero, kernel, avvio
    var nome: String {
        switch self {
        case .dfu: "Modalità DFU"
        case .pwn: "Sblocco con checkm8"
        case .ibss: "Primo caricatore (iBSS)"
        case .ibec: "Secondo caricatore (iBEC)"
        case .albero: "DeviceTree"
        case .kernel: "Kernel con SEP bridge"
        case .avvio: "Accensione di iOS"
        }
    }
}

enum Guida: Equatable { case preparati(Int), entrambi(Int), soloHome(Int) }

enum Fase: Equatable {
    case attesa, guida(Guida), lavoro(Passo), riuscito, fallito(String)
    // Downgrade
    case benvenuto, requisiti, attivazione, salvataggio, scarico(String, Double), preparazione(String), conferma, restore(String, Double), ripristinato
}

struct Guasto: Error { let msg: String; var ritenta = false; var nonAttivato = false }

@MainActor final class Motore: ObservableObject {
    /// Ultimo messaggio "ERRORE:" arrivato da prepara.sh: piu' preciso di quello generico della fase.
    var erroreScript: String?
    @Published var modo: Modo = .assente
    @Published var fase: Fase = .attesa
    @Published var registro: [String] = []
    @Published var avviso: String?
    @Published var verifica: String?

    let demo: Bool
    @Published var requisiti: [Requisito] = []
    @Published var fermoDaMinuti = 0
    /// Vero da quando il downgrade ha iniziato a scrivere sull'iPhone.
    @Published var cancellazioneIniziata = false
    @Published var falliraDowngrade = false

    @Published var bersaglio: Bersaglio?
    let radice: URL
    let archivio: URL
    var lavoro: Task<Void, Never>?
    var noti: [String: Telefono.Info] = [:]
    /// Vero se per questo iPhone ci sono file di avvio integri, cioè se il downgrade è già stato fatto.
    @Published var avviabile = false
    @Published var datiAttivazione = false
    @Published var attivazioneSaltata = false
    @Published var jailbreak = UserDefaults.standard.bool(forKey: "jailbreak") { didSet { UserDefaults.standard.set(jailbreak, forKey: "jailbreak") } }
    /// Versione iOS scelta dall'utente (per ora solo 7.0.6). Persistita come il jailbreak.
    @Published var versioneScelta = UserDefaults.standard.string(forKey: "versione") ?? "7.0.6" { didSet { UserDefaults.standard.set(versioneScelta, forKey: "versione"); aggiornaRequisiti() } }
    var preparato = false, ipswDemo = false
    var rosetta: Bool?

    /// Versione effettivamente usabile: la scelta se disponibile per il modello collegato, altrimenti la prima disponibile.
    var versione: String { Self.versioniDisponibili(modello).contains(versioneScelta) ? versioneScelta : (Self.versioniDisponibili(modello).first ?? "7.0.6") }
    /// Versioni fra cui l'utente può scegliere per il modello collegato (per la UI).
    var versioniDisponibili: [String] { Self.versioniDisponibili(modello) }

    init(demo: Bool, radice r: URL? = nil, archivio a: URL? = nil) {
        self.demo = demo
        radice = r ?? Bundle.main.resourceURL!.appendingPathComponent("tool")
        archivio = a ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Disgelo")
        if demo { modo = .recovery; bersaglio = nuovoBersaglio(1, CommandLine.arguments.contains("--gsm") ? "iPhone6,1" : "iPhone6,2"); avviabile = !CommandLine.arguments.contains("--nuovo"); return }
        Task { [weak self] in
            while let self {
                if self.lavoro == nil { await self.aggiornaModo() }
                if self.fase == .requisiti { self.aggiornaRequisiti() }
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
        }
    }

    // MARK: Dati di ogni iPhone

    func cartella(_ e: UInt64) -> URL { archivio.appendingPathComponent("dispositivi/0x" + String(e, radix: 16)) }
    var mia: URL { cartella(bersaglio?.ecid ?? 0) }
    func nuovoBersaglio(_ e: UInt64, _ modello: String = "iPhone6,2") -> Bersaglio {
        Bersaglio(ecid: e, modello: modello, versione: "7.0.6", cartella: cartella(e).appendingPathComponent("avvio"))
    }
    func scegli(_ e: UInt64, _ modello: String) {
        guard bersaglio?.ecid != e else { return }
        preparato = false; bersaglio = nuovoBersaglio(e, modello); rileggi()
        scrivi("iPhone 5s trovato" + (avviabile ? ", con i file di avvio di iOS 7.0.6." : "."))
    }
    func rileggi() {
        guard let b = bersaglio else { return }
        avviabile = Motore.controllaFile(b.cartella).isEmpty
        datiAttivazione = (try? Telefono.controlla(mia.appendingPathComponent("attivazione"), udid: nil)) != nil
        attivazioneSaltata = FileManager.default.fileExists(atPath: mia.appendingPathComponent("attivazione-saltata").path)
    }

    /// Registro senza ECID, UDID, numeri di serie e nome utente: si può incollare in una richiesta di aiuto.
    var registroCondivisibile: String { Motore.ripulisci(registro.joined(separator: "\n")) }
    nonisolated static func ripulisci(_ s: String) -> String {
        var s = s.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        for (p, m) in [("\\b[0-9a-fA-F]{40}\\b", "[codice]"), ("(?i)((?:unique ?chip ?id|ecid)[^0-9a-fx\\n]{0,14})(?:0x)?[0-9a-f]{6,16}", "$1[codice]"),
                       ("(?i)0x0*[0-9a-f]{10,13}\\b", "[codice]"), ("\\b(?:dec|hex):[0-9a-fA-F]+", "[codice]"),
                       ("(?i)((?:imei|meid|serial ?number|serialnumber|srnm|snum|chipserialno|nonce)[^0-9a-z\\n]{0,8})[0-9a-z+/=]{4,}", "$1[codice]"),
                       ("\\b[0-9]{12,16}\\b", "[codice]"), ("(?i)\\b(?:[0-9a-f]{2}:){5}[0-9a-f]{2}\\b", "[codice]")] {
            s = s.replacingOccurrences(of: p, with: m, options: .regularExpression)
        }
        return s
    }

    func scrivi(_ s: String) {
        let ora = oraStandard.string(from: Date())
        for r in s.split(whereSeparator: \.isNewline) where !r.allSatisfy(\.isWhitespace) {
            // Le barre di avanzamento riscrivono la riga: tengo solo l'ultima versione.
            registro.append("\(ora)  \(r.prefix(300))")
            if !demo { Self.suFile("\(ora)  \(r.prefix(300))\n") }
        }
        if registro.count > 600 { registro.removeFirst(registro.count - 600) }
    }

    /// Copia del registro in ~/Library/Logs/Disgelo.log, così resta anche dopo la chiusura.
    nonisolated static func suFile(_ s: String) {
        #if PROVA
        print(s, terminator: ""); return
        #endif
        let u = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Disgelo.log")
        if let h = try? FileHandle(forWritingTo: u) { defer { try? h.close() }; _ = try? h.seekToEnd(); try? h.write(contentsOf: Data(s.utf8)) }
        else { try? s.write(to: u, atomically: true, encoding: .utf8) }
    }

    // MARK: Rilevamento


    func leggiModo() async -> Modo {
        guard let b = bersaglio else { return .assente }
        let voci = USB.apple()
        if let m = USB.modoAvvio(voci, ecid: b.ecid) { return m }
        for u in USB.udidStorici(voci) {
            await conosci(u)
            if let n = noti[u], n.ecid == b.ecid { return .normale(ios: n.ios) }
        }
        // Un dispositivo scollegato può tornare con un'altra versione di iOS.
        if USB.udidStorici(voci).isEmpty { noti = [:] }
        return .assente
    }

    private func conosci(_ u: String) async {
        if noti[u] == nil, let i = await Task.detached(operation: { Telefono.info(u) }).value { noti[u] = i }
    }

    /// Sceglie l'iPhone su cui lavorare: resta su quello di prima finché è collegato.
    private func cerca() async {
        let voci = USB.apple()
        // Entrambi i 5s vanno bene: GSM (iPhone6,1) e Global (iPhone6,2). Tengo ecid e modello.
        var buoni: [(UInt64, String)] = []
        for v in voci { if let s = USB.scheda(v.seriale), let e = USB.ecid(v.seriale) { buoni.append((e, s)) } }
        for u in USB.udidStorici(voci) { await conosci(u); if let n = noti[u], n.modello == "iPhone6,1" || n.modello == "iPhone6,2" { buoni.append((n.ecid, n.modello)) } }
        guard lavoro == nil else { return }
        if let (e, mdl) = buoni.first, !buoni.contains(where: { $0.0 == bersaglio?.ecid }) {
            // Con le schermate del downgrade aperte non si cambia iPhone di nascosto: si torna all'inizio.
            if bersaglio != nil, fase != .attesa { fase = .attesa }
            scegli(e, mdl)
        }
    }

    private func aggiornaModo() async {
        await cerca()
        let m = await leggiModo()
        if lavoro == nil, m != modo { modo = m }
    }

    // MARK: Verifica dei file

    nonisolated static func controllaFile(_ radice: URL) -> [String] {
        guard let t = try? String(contentsOf: radice.appendingPathComponent("impronte.txt"), encoding: .utf8) else { return ["impronte.txt"] }
        return t.split(whereSeparator: \.isNewline).compactMap { r in
            let nome = String(r.dropFirst(66)), attesa = String(r.prefix(64))
            guard let d = try? Data(contentsOf: radice.appendingPathComponent(nome)) else { return nome }
            return SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() == attesa ? nil : nome
        }
    }

    func controlla() {
        let r = radice, a = bersaglio?.cartella, c = avviabile
        Task {
            let rotti = await Task.detached { Motore.controllaFile(r) + (c ? Motore.controllaFile(a!) : []) }.value
            verifica = rotti.isEmpty ? "Tutti i file sono integri." : "File mancanti o rovinati: " + rotti.joined(separator: ", ")
            scrivi("Controllo file: " + verifica!)
        }
    }

    // MARK: Avvio

    func avvia() {
        guard lavoro == nil else { return }
        guard demo || liberaUSB() else { return }
        avviso = nil; verifica = nil
        scrivi("--- Avvio, Disgelo \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "?"), \(dataNumerica.string(from: Date()))")
        falliraDowngrade = false; cancellazioneIniziata = false
        lancia(poi: .riuscito) { if self.demo { try await self.sequenzaDemo() } else { try await self.sequenza() } }
    }

    /// Esegue un lavoro alla volta, tenendo sveglio il Mac.
    func lancia(poi: Fase, _ f: @escaping @MainActor () async throws -> Void) {
        let veglia = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Disgelo sta lavorando sull'iPhone")
        lavoro = Task {
            defer { ProcessInfo.processInfo.endActivity(veglia) }
            do {
                try await f()
                fase = poi
                NSSound(named: "Glass")?.play()
            } catch is CancellationError {
                scrivi("Annullato."); fase = falliraDowngrade ? (preparato ? .conferma : .requisiti) : .attesa
            } catch {
                let m = (error as? Guasto)?.msg ?? error.localizedDescription
                scrivi("ERRORE: " + m); fase = .fallito(m)
                NSSound(named: "Basso")?.play()
            }
            lavoro = nil
        }
    }

    /// Spotify apre in esclusiva gli iPhone collegati: se lo fa durante checkm8, l'exploit salta e l'iPhone si riavvia.
    func liberaUSB() -> Bool {
        #if PROVA
        return true
        #endif
        let n = Figli.fermaResti("gaster", eseguibile: radice.appendingPathComponent("bin/gaster").path)
        if n > 0 { scrivi("Fermati \(n) processi gaster rimasti da un tentativo precedente.") }
        let tutti = { Figli.aperti("/Spotify.app/Contents/MacOS/Spotify") }
        if let altro = tutti().first(where: { $0.uid != getuid() }) {
            let a = NSAlert()
            a.messageText = tr("Spotify è aperto nell'account “\(altro.utente)”")
            a.informativeText = tr("Prova ad aprire l'iPhone via USB e fa fallire lo sblocco. Passa a quell'account, chiudi Spotify e torna qui: da questo account non posso farlo.")
            a.addButton(withTitle: tr("Annulla")); a.addButton(withTitle: tr("Continua lo stesso"))
            guard a.runModal() == .alertSecondButtonReturn else { return false }
            scrivi("Spotify lasciato aperto in un altro account.")
        }
        let spotify = { tutti().filter { $0.uid == getuid() }.map(\.pid) }
        guard !spotify().isEmpty else { return true }
        let a = NSAlert()
        a.messageText = tr("Chiudere Spotify?")
        a.informativeText = tr("Spotify prova ad aprire l'iPhone via USB e fa fallire lo sblocco. Potrai riaprirlo appena iOS 7 è partito.")
        a.addButton(withTitle: tr("Chiudi Spotify e continua")); a.addButton(withTitle: tr("Annulla")); a.addButton(withTitle: tr("Continua lo stesso"))
        switch a.runModal() {
        case .alertFirstButtonReturn:
            spotify().forEach { kill($0, SIGTERM) }
            let fine = Date().addingTimeInterval(6)
            while Date() < fine, !spotify().isEmpty { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
            if !spotify().isEmpty { fase = .fallito("Spotify non si è chiuso. Chiudilo a mano e riprova."); return false }
            scrivi("Spotify chiuso."); return true
        case .alertThirdButtonReturn: scrivi("Spotify lasciato aperto."); return true
        default: return false
        }
    }

    func annulla() { lavoro?.cancel() }
    func ricomincia() { if lavoro == nil { fase = .attesa } }

    /// Quante volte tentare l'accensione prima di arrendersi: un singolo "tornato in Recovery" si risolve spesso da solo al tentativo successivo.
    private let tentativiAvvio = 3

    private func sequenza() async throws {
        guard let b = bersaglio else { throw Guasto(msg: "Non vedo l'iPhone 5s. Controlla il cavo e riprova.") }
        fase = .lavoro(.dfu)
        let r = radice
        let (app, avvio) = await Task.detached { (Motore.controllaFile(r), Motore.controllaFile(b.cartella)) }.value
        guard app.isEmpty else { throw Guasto(msg: "File rovinati nell'app: \(app.joined(separator: ", ")). Scarica di nuovo Disgelo.") }
        guard avvio.isEmpty else { throw Guasto(msg: "Mancano i file di avvio di questo iPhone, o sono rovinati: \(avvio.joined(separator: ", ")).") }

        for tentativo in 1...tentativiAvvio {
            try await sblocca(b)

            fase = .lavoro(.ibss);   try await invia(b.cartella.appendingPathComponent("iBSS.img4"), b)
            try await aspetta(5);    try await presente(b)
            fase = .lavoro(.ibec);   try await invia(b.cartella.appendingPathComponent("iBEC.img4"), b)
            try await aspetta(5);    try await presente(b)
            fase = .lavoro(.albero); try await invia(b.cartella.appendingPathComponent("DeviceTree.img4"), b); await comando("devicetree", b)
            fase = .lavoro(.kernel); try await invia(b.cartella.appendingPathComponent("Kernelcache.img4"), b); await comando("bootx", b)

            fase = .lavoro(.avvio)
            scrivi("Kernel avviato: aspetto che iOS risponda.")
            try await aspetta(15)
            noti = [:]
            var tornato = false
            let ok = try await attendi(240) {
                let m = await self.leggiModo()
                if m == .recovery { tornato = true }
                if case .normale = m { self.modo = m; return true }
                return tornato
            }
            if !tornato {
                if !ok { avviso = "I file sono stati inviati, ma il Mac non vede ancora iOS. Guarda lo schermo dell'iPhone: potrebbe servire lo sblocco." }
                return
            }
            guard tentativo < tentativiAvvio else {
                throw Guasto(msg: "L'iPhone è tornato in Recovery durante l'accensione, anche dopo \(tentativiAvvio) tentativi. Riprova più tardi: se si ripete sempre, copia il registro.")
            }
            scrivi("Tornato in Recovery: riprovo (tentativo \(tentativo + 1) di \(tentativiAvvio))...")
        }
    }

    /// Porta l'iPhone in DFU sbloccato, da qualsiasi stato parta.
    func sblocca(_ b: Bersaglio) async throws {
        modo = await leggiModo()
        if modo == .assente { throw Guasto(msg: "Non vedo l'iPhone 5s. Controlla il cavo e riprova.") }
        if case .dfu = modo {} else { try await guidaDFU(b) }

        fase = .lavoro(.pwn)
        if modo != .dfu(pwned: true) {
            let e = b.ecid
            _ = try await gaster("pwn", limite: 60) { USB.modoAvvio(USB.apple(), ecid: e) == .recovery }
            if USB.modoAvvio(USB.apple(), ecid: e) == .recovery {
                throw Guasto(msg: "L'iPhone si è riavviato durante lo sblocco. A volte succede: riprova. Se si ripete, chiudi i programmi che usano l'USB o cambia porta.")
            }
        }
        _ = try await gaster("reset", limite: 20)
        try await aspetta(1)
        guard try await attendi(10, {
            if await self.leggiModo() == .dfu(pwned: true) { return true }
            return await self.irecovery(["-q"], b, limite: 10).testo.contains("PWND")
        }) else {
            throw Guasto(msg: "checkm8 non è riuscito. Capita: riprova, magari con un'altra porta o un altro cavo USB.")
        }
        modo = .dfu(pwned: true)
        try await aspetta(5)
    }

    private func guidaDFU(_ b: Bersaglio) async throws {
        // La prima volta c'è più tempo per leggere e trovare i tasti.
        let esperto = UserDefaults.standard.bool(forKey: "dfuRiuscito")
        // Prima l'istruzione ferma, senza numero: il tempo di leggerla e trovare i tasti. Poi parte il conto.
        fase = .guida(.preparati(0)); try await aspetta(esperto ? 1.8 : 2.8)
        for i in stride(from: esperto ? 4 : 10, to: 0, by: -1) { fase = .guida(.preparati(i)); try await aspetta(1) }
        NSSound(named: "Tink")?.play()
        for i in stride(from: 10, to: 0, by: -1) { fase = .guida(.entrambi(i)); try await aspetta(1) }
        NSSound(named: "Ping")?.play()
        for i in 0..<15 {
            fase = .guida(.soloHome(i))
            try await aspetta(1)
            switch USB.modoAvvio(USB.apple(), ecid: b.ecid) {
            case .dfu(let p)?:
                modo = .dfu(pwned: p); scrivi("DFU raggiunto."); UserDefaults.standard.set(true, forKey: "dfuRiuscito"); NSSound(named: "Glass")?.play(); return
            case .recovery? where i > 4:
                throw Guasto(msg: "È entrato in Recovery invece che in DFU. Lascia i tasti e riprova, rilasciando Power appena senti il suono.")
            default: break
            }
        }
        throw Guasto(msg: "Il DFU non è partito. Lascia i tasti e riprova: Power si rilascia al suono, Home resta premuto.")
    }

    func aspetta(_ s: Double) async throws { try await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }

    func attendi(_ s: Double, _ ok: () async -> Bool) async throws -> Bool {
        let fine = Date().addingTimeInterval(s)
        while Date() < fine { if await ok() { return true }; try await aspetta(1) }
        return false
    }

    func presente(_ b: Bersaglio) async throws {
        guard try await attendi(15, { USB.modoAvvio(USB.apple(), ecid: b.ecid) != nil }) else {
            throw Guasto(msg: "L'iPhone è sparito dopo l'invio. Rimettilo in DFU e riprova.")
        }
    }

    private func gaster(_ a: String, limite: Double, interrompi: (@Sendable () -> Bool)? = nil) async throws -> Esito {
        scrivi("gaster \(a)")
        let r = await esegui(radice.appendingPathComponent("bin/gaster"), [a], limite: limite, interrompi: interrompi)
        scrivi(r.testo)
        if r.scaduto { throw Guasto(msg: "checkm8 non risponde. Rimetti l'iPhone in DFU e riprova.") }
        return r
    }

    private func irecovery(_ a: [String], _ b: Bersaglio, limite: Double) async -> Esito {
        scrivi("irecovery " + a.map { ($0 as NSString).lastPathComponent }.joined(separator: " "))
        let r = await esegui(radice.appendingPathComponent("bin/irecovery"), ["-i", b.ecidHex] + a, limite: limite)
        let ultime = r.testo.split(whereSeparator: \.isNewline)
        if let u = ultime.last { scrivi(String(u)) }
        return r
    }

    func invia(_ f: URL, _ b: Bersaglio) async throws {
        let r = await irecovery(["-f", f.path], b, limite: 90)
        guard r.codice == 0, !r.scaduto, !r.testo.contains("ERROR") else {
            throw Guasto(msg: "Invio di \(f.lastPathComponent) non riuscito. Rimetti l'iPhone in DFU e riprova.")
        }
    }

    /// Dopo questi comandi il dispositivo può scollegarsi: l'esito vero si vede dal passo seguente.
    private func comando(_ c: String, _ b: Bersaglio) async { _ = await irecovery(["-c", c], b, limite: 15) }

    // MARK: Demo (nessun contatto con l'iPhone)

    private func sequenzaDemo() async throws {
        scrivi("DEMO: nessun comando viene inviato all'iPhone.")
        fase = .guida(.preparati(0)); try await aspetta(2)
        for i in stride(from: 4, to: 0, by: -1) { fase = .guida(.preparati(i)); try await aspetta(1) }
        for i in stride(from: 10, to: 0, by: -1) { fase = .guida(.entrambi(i)); try await aspetta(0.5) }
        for i in 0..<4 { fase = .guida(.soloHome(i)); try await aspetta(0.7) }
        for p in Passo.allCases where p != .dfu { fase = .lavoro(p); scrivi("DEMO: " + p.nome); try await aspetta(2) }
        modo = .normale(ios: versione)
    }
}
