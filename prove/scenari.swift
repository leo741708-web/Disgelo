import Foundation
import AppKit
// Uso: prova <caso> <tool> <archivio> <file con le voci USB> <socket usbmuxd> [cartella IPSW] [password]
let A = CommandLine.arguments, caso = A[1], tool = URL(fileURLWithPath: A[2]), arch = URL(fileURLWithPath: A[3]), stato = A[4]
@main enum P { @MainActor static func main() async {
    setvbuf(stdout, nil, _IOLBF, 0); Telefono.presa = A[5]
    if A.count > 6 { UserDefaults.standard.setVolatileDomain(["cartellaIPSW": A[6], "dfuRiuscito": true], forName: UserDefaults.argumentDomain) }
    USB.finta = { ((try? String(contentsOfFile: stato, encoding: .utf8)) ?? "").split(separator: "\n").compactMap { r in
        let p = r.split(separator: " ", maxSplits: 1); return Int(p[0], radix: 16).map { USB.Voce(pid: $0, seriale: String(p[1])) } } }
    var ok = true; func v(_ n: String, _ c: Bool) { print("[\(caso)] \(c ? "OK " : "NO ") \(n)"); if !c { ok = false } }
    let fm = FileManager.default, m = Motore(demo: false, radice: tool, archivio: arch)
    func attendi(_ s: Double) async { let f = Date() + s; while m.lavoro != nil, Date() < f { try? await Task.sleep(for: .milliseconds(100)) } }
    func esiste(_ p: String) -> Bool { fm.fileExists(atPath: m.mia.appendingPathComponent(p).path) }
    var errore: String { if case .fallito(let e) = m.fase { return e }; return "" }
    try? await Task.sleep(for: .seconds(2.5))
    if caso == "modello" { v("GSM riconosciuto come iPhone6,1", m.bersaglio?.modello == "iPhone6,1" && !m.avviabile); exit(ok ? 0 : 1) }
    guard let b = m.bersaglio else { print("[\(caso)] NO  iPhone non trovato"); exit(1) }
    if caso.hasPrefix("nuovo") {
        v("trovato acceso con iOS 12.5.8", m.modo == .normale(ios: "12.5.8")); v("niente avvio proposto", !m.avviabile && !m.datiAttivazione)
        m.apriDowngrade(); try? await Task.sleep(for: .seconds(2)); v("Prepara bloccato senza dati", !m.tuttoPronto && m.rosetta == true)
        m.salvaAttivazione(password: A[7]); await attendi(40)
        if caso != "nuovo" { print("   ", errore); v("errore chiaro, niente salvato", !errore.isEmpty && !esiste("attivazione") && !m.datiAttivazione); v("password non nel registro", !m.registro.joined().contains(A[7])); exit(ok ? 0 : 1) }
        if !errore.isEmpty { print("   ", errore) }
        v("dati salvati", m.datiAttivazione && m.fase == .requisiti); v("password non nel registro", !m.registro.joined().contains(A[7]))
        let per = (try? fm.attributesOfItem(atPath: m.attivazione.path))?[.posixPermissions] as? Int; v("cartella privata", per == 0o700)
        for r in m.requisiti { print("    \(r.ok) \(r.testo)") }
        v("ora si può preparare", m.tuttoPronto)
        let t0 = Date(); m.preparaDowngrade(); await attendi(400); print("    \(Int(-t0.timeIntervalSinceNow)) s \(errore)")
        v("arriva alla conferma", m.fase == .conferma && m.ceIPSWPronto && esiste("cantiere/iBEC-restore.img4") && esiste("cantiere/boot/Kernelcache.img4"))
        let c = m.registroCondivisibile, h = String(b.ecid, radix: 16)
        try! c.write(toFile: stato + ".condiviso", atomically: true, encoding: .utf8)
        v("registro condivisibile senza codici", !c.lowercased().contains(h) && !c.contains(String(b.ecid)) && !c.contains(NSUserName()))
        exit(ok ? 0 : 1)
    }
    if caso == "avvio" { v("riconosce i file di avvio", m.avviabile); m.avvia(); try? await Task.sleep(for: .seconds(55)); print("    \(m.fase) \(errore)"); if case .lavoro(.avvio) = m.fase { v("arriva all'accensione", true) } else { v("arriva all'accensione", false) }; exit(ok ? 0 : 1) }
    m.falliraDowngrade = true; m.preparato = true; m.fase = .conferma
    var ultimo = 0.0, indietro = false; m.ripristina()
    let g = Task { @MainActor in while true { if case .restore(_, let x) = m.fase { if x < ultimo { indietro = true }; ultimo = x }; try? await Task.sleep(for: .milliseconds(15)) } }
    await attendi(80); g.cancel()
    let chiamato = (try? String(contentsOfFile: stato + ".arg", encoding: .utf8)) ?? "", fallito = !errore.isEmpty
    switch caso {
    case "successo":
        v("ripristinato", m.fase == .ripristinato); v("percentuale solo in avanti", !indietro && ultimo > 0.9)
        v("ECID esatto e IPSW giusto", chiamato.contains("-i|\(b.ecidHex)|-e|-y|\(m.ipswPronto.path)")); v("file di avvio in uso", m.avviabile && esiste("avvio/Kernelcache.img4"))
        try! Data("x".utf8).write(to: b.cartella.appendingPathComponent("iBSS.img4")); m.rileggi(); v("se si rovinano se ne accorge", !m.avviabile)
    case "guasto-prima": v("fallito, non cancellato, niente avvio", fallito && !m.cancellazioneIniziata && !m.avviabile)
    case "guasto-dopo", "senza-DONE": v("fallito, cancellato in parte, niente avvio", fallito && m.cancellazioneIniziata && !m.avviabile)
    case "altro-iphone", "altro-tardi": v("bloccato prima di idevicerestore", fallito && chiamato.isEmpty && !m.cancellazioneIniziata)
    default: v("caso sconosciuto", false) }
    exit(ok ? 0 : 1)
} }
