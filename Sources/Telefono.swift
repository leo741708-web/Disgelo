import Foundation

/// Parla con l'iPhone acceso tramite usbmuxd, il servizio di macOS: nessun programma da installare e nessuna rete Wi-Fi.
enum Telefono {
    struct Info: Equatable { let ecid: UInt64, modello: String, ios: String, attivazione: String? }
    nonisolated(unsafe) static var presa = "/var/run/usbmuxd"

    // MARK: Lettura e scrittura

    static func scriviTutto(_ f: Int32, _ d: Data) -> Bool {
        d.withUnsafeBytes { p in
            var o = 0
            while o < p.count { let n = write(f, p.baseAddress! + o, p.count - o); if n < 0 && errno == EINTR { continue }; if n <= 0 { return false }; o += n }
            return true
        }
    }
    private static func leggi(_ f: Int32, _ quanti: Int) -> Data? {
        var b = [UInt8](repeating: 0, count: quanti), o = 0
        while o < quanti {
            let n = b.withUnsafeMutableBytes { read(f, $0.baseAddress! + o, quanti - o) }
            if n < 0 && errno == EINTR { continue }
            if n <= 0 { return nil }
            o += n
        }
        return Data(b)
    }
    private static func xml(_ o: [String: Any]) -> Data { (try? PropertyListSerialization.data(fromPropertyList: o, format: .xml, options: 0)) ?? Data() }
    private static func plist(_ d: Data) -> [String: Any]? { (try? PropertyListSerialization.propertyList(from: d, format: nil)) as? [String: Any] }
    private static func senzaSIGPIPE(_ f: Int32) { var uno: Int32 = 1; setsockopt(f, SOL_SOCKET, SO_NOSIGPIPE, &uno, 4) }

    // MARK: usbmuxd

    private static func apri() -> Int32? {
        let f = socket(AF_UNIX, SOCK_STREAM, 0); guard f >= 0 else { return nil }
        _ = fcntl(f, F_SETFD, FD_CLOEXEC); senzaSIGPIPE(f)
        var t = timeval(tv_sec: 8, tv_usec: 0)
        setsockopt(f, SOL_SOCKET, SO_RCVTIMEO, &t, socklen_t(MemoryLayout<timeval>.size))
        var a = sockaddr_un(); a.sun_family = sa_family_t(AF_UNIX)
        let ok = presa.withCString { s in withUnsafeMutableBytes(of: &a.sun_path) { p in strlcpy(p.baseAddress!.assumingMemoryBound(to: CChar.self), s, p.count) < p.count } }
        let r = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(f, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
        guard ok, r == 0 else { close(f); return nil }
        return f
    }
    private static func chiedi(_ f: Int32, _ m: [String: Any]) -> [String: Any]? {
        var m = m; m["ClientVersionString"] = "Disgelo"; m["ProgName"] = "Disgelo"; m["kLibUSBMuxVersion"] = 3
        let corpo = xml(m); var d = Data()
        for v in [UInt32(corpo.count + 16), 1, 8, 1] { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        guard scriviTutto(f, d + corpo), let t = leggi(f, 16) else { return nil }
        let n = Int(t[0]) | Int(t[1]) << 8 | Int(t[2]) << 16 | Int(t[3]) << 24
        guard n > 16, n < 4 << 20, let r = leggi(f, n - 16) else { return nil }
        return plist(r)
    }
    /// Apre una connessione via cavo a una porta dell'iPhone. nil se la porta è chiusa o l'iPhone non c'è.
    static func collega(_ udid: String, porta: UInt16) -> Int32? {
        guard let f = apri() else { return nil }
        guard let l = chiedi(f, ["MessageType": "ListDevices"])?["DeviceList"] as? [[String: Any]],
              let id = l.first(where: { let p = $0["Properties"] as? [String: Any]; return p?["SerialNumber"] as? String == udid && p?["ConnectionType"] as? String != "Network" })?["DeviceID"] as? Int,
              chiedi(f, ["MessageType": "Connect", "DeviceID": id, "PortNumber": Int(porta.bigEndian)])?["Number"] as? Int == 0
        else { close(f); return nil }
        return f
    }

    // MARK: lockdown (solo dati leggibili senza autorizzazione)

    static func info(_ udid: String) -> Info? {
        guard let f = collega(udid, porta: 62078) else { return nil }
        defer { close(f) }
        func valore(_ k: String?) -> Any? {
            var q: [String: Any] = ["Request": "GetValue", "Label": "Disgelo"]; if let k { q["Key"] = k }
            let c = xml(q); var d = Data(); withUnsafeBytes(of: UInt32(c.count).bigEndian) { d.append(contentsOf: $0) }
            guard scriviTutto(f, d + c), let t = leggi(f, 4) else { return nil }
            let n = t.reduce(0) { $0 << 8 | Int($1) }
            guard n > 0, n < 4 << 20, let r = leggi(f, n) else { return nil }
            return plist(r)?["Value"]
        }
        guard let v = valore(nil) as? [String: Any],
              let e = (v["UniqueChipID"] ?? valore("UniqueChipID")) as? NSNumber, let m = modello(v) else { return nil }
        return Info(ecid: e.uint64Value, modello: m, ios: v["ProductVersion"] as? String ?? "?", attivazione: (v["ActivationState"] ?? valore("ActivationState")) as? String)
    }

    /// Il modello del 5s. Su iOS 7 lockdown non espone ProductType, ma dà HardwareModel (N51AP/N53AP) e BoardId (0/2).
    static func modello(_ v: [String: Any]) -> String? {
        if let p = v["ProductType"] as? String { return p }
        switch (v["HardwareModel"] as? String)?.uppercased() {
        case "N51AP": return "iPhone6,1"
        case "N53AP": return "iPhone6,2"
        default: break
        }
        switch (v["BoardId"] as? NSNumber)?.intValue {
        case 0: return "iPhone6,1"
        case 2: return "iPhone6,2"
        default: return nil
        }
    }

    // MARK: SSH attraverso il cavo

    /// Una porta locale del Mac collegata, via cavo, a una porta dell'iPhone.
    final class Tunnel: @unchecked Sendable {
        let porta: UInt16
        private let ascolto: Int32
        init?(_ udid: String, _ remota: UInt16) {
            let s = socket(AF_INET, SOCK_STREAM, 0); guard s >= 0 else { return nil }
            _ = fcntl(s, F_SETFD, FD_CLOEXEC)
            var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_addr.s_addr = inet_addr("127.0.0.1"); a.sin_port = 0
            var n = socklen_t(MemoryLayout<sockaddr_in>.size)
            let ok = withUnsafeMutablePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, n) == 0 && listen(s, 4) == 0 && getsockname(s, $0, &n) == 0 } }
            guard ok else { close(s); return nil }
            ascolto = s; porta = UInt16(bigEndian: a.sin_port)
            Thread.detachNewThread {
                while true {
                    let c = accept(s, nil, nil); if c < 0 { if errno == EINTR { continue }; return }
                    _ = fcntl(c, F_SETFD, FD_CLOEXEC); Telefono.senzaSIGPIPE(c)
                    guard let t = Telefono.collega(udid, porta: remota) else { close(c); continue }
                    var mai = timeval(); setsockopt(t, SOL_SOCKET, SO_RCVTIMEO, &mai, socklen_t(MemoryLayout<timeval>.size))
                    let g = DispatchGroup()
                    for (da, a) in [(c, t), (t, c)] {
                        g.enter()
                        Thread.detachNewThread {
                            var b = [UInt8](repeating: 0, count: 32768)
                            while true { let n = read(da, &b, b.count); if n < 0 && errno == EINTR { continue }; if n <= 0 || !Telefono.scriviTutto(a, Data(b[0..<n])) { break } }
                            shutdown(a, SHUT_WR); g.leave()
                        }
                    }
                    g.notify(queue: .global()) { close(c); close(t) }
                }
            }
        }
        deinit { shutdown(ascolto, SHUT_RDWR); close(ascolto) }
    }

    static let file: [(nome: String, percorsi: [String])] = [
        ("activation_record.plist", ["/private/var/containers/Data/System/*/Library/activation_records/activation_record.plist",
                                     "/private/var/mobile/Library/mad/activation_records/activation_record.plist",
                                     "/private/var/root/Library/Lockdown/activation_records/activation_record.plist"]),
        ("IC-Info.sisv", ["/private/var/mobile/Library/FairPlay/iTunes_Control/iTunes/IC-Info.sisv"]),
        ("com.apple.commcenter.device_specific_nobackup.plist", ["/private/var/wireless/Library/Preferences/com.apple.commcenter.device_specific_nobackup.plist"]),
    ]

    /// Copia i dati di attivazione in `dove`. Sull'iPhone legge soltanto.
    /// Prova a turno tutte le porte SSH raggiungibili (22 e 44) con un secondo giro:
    /// una porta può rispondere senza essere SSH, e subito dopo il jailbreak il server
    /// SSH può metterci un attimo a mandare il banner (banner exchange).
    static func salvaAttivazione(udid: String, password: String, dove: URL, log: @Sendable (String) -> Void = { _ in }) throws {
        for p in [UInt16(22), 44] { log(sondaBanner(udid, porta: p)) }   // diagnostica: cosa risponde ogni porta
        let porte = [UInt16(22), 44].filter { p in collega(udid, porta: p).map { close($0); return true } ?? false }
        let nessunSSH = Guasto(msg: "Sull'iPhone non risponde nessun SSH. Controlla che il jailbreak sia attivo e che OpenSSH sia installato, poi sblocca l'iPhone e riprova.")
        guard !porte.isEmpty else { throw nessunSSH }
        var ultimo: Error = nessunSSH
        for tentativo in 1...2 {
            for porta in porte {
                do { try raccogli(udid: udid, porta: porta, password: password, dove: dove, log: log); return }
                catch let e as Guasto where !e.ritenta { throw e }   // password sbagliata o dati mancanti: inutile insistere
                catch { ultimo = error }
            }
            if tentativo < 2 { Thread.sleep(forTimeInterval: 3) }
        }
        throw ultimo
    }

    /// Diagnostica: apre la porta via cavo e legge i primi byte (il banner SSH), con un breve timeout.
    static func sondaBanner(_ udid: String, porta: UInt16) -> String {
        guard let f = collega(udid, porta: porta) else { return "SSH porta \(porta): chiusa (nessun servizio)" }
        defer { close(f) }
        var tv = timeval(tv_sec: 6, tv_usec: 0)
        setsockopt(f, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var b = [UInt8](repeating: 0, count: 64); let n = read(f, &b, b.count)
        if n <= 0 { return "SSH porta \(porta): aperta ma nessun banner in 6s (n=\(n), errno=\(errno))" }
        let s = String(decoding: b[0..<n], as: UTF8.self).replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
        return "SSH porta \(porta): primi \(n) byte: \(s.prefix(48))"
    }

    /// Un singolo tentativo di raccolta su una porta SSH. Gli errori di connessione sono `ritenta`.
    private static func raccogli(udid: String, porta: UInt16, password: String, dove: URL, log: @Sendable (String) -> Void = { _ in }) throws {
        guard let t = Tunnel(udid, porta) else { throw Guasto(msg: "Connessione all'iPhone non riuscita.", ritenta: true) }
        let fm = FileManager.default, tmp = fm.temporaryDirectory.appendingPathComponent("disgelo-" + UUID().uuidString)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: tmp) }
        // ssh chiede la password a questo script, che la legge dall'ambiente: non finisce né su disco né nel registro.
        let chiedi = tmp.appendingPathComponent("chiedi.sh")
        try "#!/bin/sh\nprintf '%s\\n' \"$DISGELO_SSH\"\n".write(to: chiedi, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: chiedi.path)
        for f in file {
            let u = tmp.appendingPathComponent(f.nome)
            fm.createFile(atPath: u.path, contents: nil, attributes: [.posixPermissions: 0o600])
            let p = Process(), err = tmp.appendingPathComponent("errori")
            fm.createFile(atPath: err.path, contents: nil)
            p.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
            p.arguments = ["-F", "/dev/null", "-v", "-T", "-p", "\(t.porta)"] + ["UserKnownHostsFile=/dev/null", "StrictHostKeyChecking=no", "LogLevel=VERBOSE", "ConnectTimeout=20", "ServerAliveInterval=5",
                "NumberOfPasswordPrompts=1", "PubkeyAuthentication=no", "PreferredAuthentications=password,keyboard-interactive", "HostKeyAlgorithms=+ssh-rsa",
                "KexAlgorithms=+diffie-hellman-group14-sha1,diffie-hellman-group1-sha1", "Ciphers=+aes128-cbc,3des-cbc,aes256-cbc", "MACs=+hmac-sha1"].flatMap { ["-o", $0] }
                + ["root@127.0.0.1", "for f in \(f.percorsi.joined(separator: " ")); do if [ -f \"$f\" ]; then cat \"$f\"; exit 0; fi; done; exit 3"]
            p.environment = ["PATH": "/usr/bin:/bin", "HOME": NSHomeDirectory(), "DISPLAY": ":0", "SSH_ASKPASS": chiedi.path, "SSH_ASKPASS_REQUIRE": "force", "DISGELO_SSH": password]
            let out = try FileHandle(forWritingTo: u), e = try FileHandle(forWritingTo: err)
            p.standardInput = FileHandle.nullDevice; p.standardOutput = out; p.standardError = e
            try p.run(); Figli.nato(p.processIdentifier)
            let fine = Date() + 60
            while p.isRunning, Date() < fine { usleep(50_000) }
            if p.isRunning { p.terminate() }
            p.waitUntilExit(); Figli.finito(p.processIdentifier); try? out.close(); try? e.close()
            let testo = (try? String(contentsOf: err, encoding: .utf8)) ?? ""
            if testo.contains("Permission denied") { throw Guasto(msg: "La password di root non è giusta. Se non l'hai mai cambiata è “alpine”.") }
            if p.terminationStatus == 3 { throw Guasto(msg: "Sull'iPhone manca \(f.nome). L'iPhone deve essere attivato: completa la configurazione iniziale e riprova.") }
            guard p.terminationStatus == 0 else {
                log("SSH porta \(t.porta) [\(f.nome)]: uscita \(p.terminationStatus) — \(testo.suffix(500))")
                throw Guasto(msg: "Copia di \(f.nome) non riuscita (codice \(p.terminationStatus)). Tieni l'iPhone sbloccato e riprova. \(testo.prefix(160))", ritenta: true)
            }
        }
        try controlla(tmp, udid: udid)
        let nuovo = dove.deletingLastPathComponent().appendingPathComponent("attivazione.nuova")
        try? fm.removeItem(at: nuovo)
        try fm.createDirectory(at: nuovo, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        for f in file { try fm.copyItem(at: tmp.appendingPathComponent(f.nome), to: nuovo.appendingPathComponent(f.nome)) }
        try? fm.removeItem(at: dove); try fm.moveItem(at: nuovo, to: dove)
    }

    /// I dati devono essere completi e di questo iPhone. Con udid nil si controlla solo che siano completi.
    static func controlla(_ dir: URL, udid: String?) throws {
        func leggiFile(_ n: String) -> Data { (try? Data(contentsOf: dir.appendingPathComponent(n))) ?? Data() }
        let rec = plist(leggiFile(file[0].nome)), token = rec?["AccountToken"] as? Data
        guard let token, rec?["AccountTokenSignature"] != nil, rec?["FairPlayKeyData"] != nil else { throw Guasto(msg: "I dati di attivazione sono incompleti: l'iPhone non risulta attivato.") }
        guard !leggiFile(file[1].nome).isEmpty, plist(leggiFile(file[2].nome)) != nil else { throw Guasto(msg: "I dati di attivazione sono incompleti: riprova il salvataggio.") }
        if let udid, !String(decoding: token, as: UTF8.self).contains(udid) { throw Guasto(msg: "I dati di attivazione sono di un altro iPhone.") }
    }
}
