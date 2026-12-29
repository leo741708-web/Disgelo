import Foundation
import AppKit
// Prova del riuso dell'IPSW gia' costruito.
//   Uso: cache <cartella tool> <cartella archivio di prova>
// Fino alla build 32 il Motore cancellava l'IPSW costruito a ogni avvio, quindi la
// preparazione (il passo piu' lungo) andava rifatta ogni volta che si riapriva l'app.
// Dalla 33 non lo cancella piu': si rifa' solo se gli strumenti sono cambiati, e lo si
// capisce dal marcatore iOS7.ipsw.tool, che contiene l'impronta di impronte.txt.
// Questa prova fallisce (4 file su 4 spariti) se qualcuno rimette la cancellazione.

let A = CommandLine.arguments
let tool = URL(fileURLWithPath: A[1]), archivio = URL(fileURLWithPath: A[2])
let fm = FileManager.default
let marcatori = ["iOS7.ipsw", "iOS7.ipsw.sha256", "iOS7.ipsw.jb", "iOS7.ipsw.ver", "iOS7.ipsw.tool"]
var ok = true
func v(_ n: String, _ c: Bool) { print("  \(c ? "ok  " : "NO  ")\(n)"); if !c { ok = false } }

@main enum Prova { @MainActor static func main() async {
    setvbuf(stdout, nil, _IOLBF, 0)
    let dev = archivio.appendingPathComponent("dispositivi/0x1111111111111")
    try? fm.removeItem(at: archivio)
    try? fm.createDirectory(at: dev, withIntermediateDirectories: true)

    // Un IPSW gia' pronto, come lo lascia una preparazione riuscita.
    let impronta = Motore.improntaStrumenti(tool)
    for (n, c) in zip(marcatori, ["ipsw finto", "impronta finta", "0", "7.0.6", impronta]) {
        try? c.write(to: dev.appendingPathComponent(n), atomically: true, encoding: .utf8)
    }
    func rimasti() -> Int { marcatori.filter { fm.fileExists(atPath: dev.appendingPathComponent($0).path) }.count }

    // Due avvii di fila: e' il secondo che prima spazzava via tutto.
    for giro in 1...2 {
        _ = Motore(demo: false, radice: tool, archivio: archivio)
        try? await Task.sleep(nanoseconds: 1_200_000_000)
        v("avvio \(giro): i \(marcatori.count) marcatori sono ancora al loro posto (\(rimasti()))", rimasti() == marcatori.count)
    }

    let salvato = (try? String(contentsOf: dev.appendingPathComponent("iOS7.ipsw.tool"), encoding: .utf8)) ?? ""
    v("l'impronta salvata combacia: l'IPSW verrebbe riusato", !salvato.isEmpty && salvato == Motore.improntaStrumenti(tool))

    // Un aggiornamento dell'app cambia impronte.txt, quindi l'IPSW va rifatto.
    let imp = tool.appendingPathComponent("impronte.txt")
    let originale = (try? String(contentsOf: imp, encoding: .utf8)) ?? ""
    try? (originale + "0000  ./strumento-nuovo\n").write(to: imp, atomically: true, encoding: .utf8)
    v("strumenti cambiati: l'impronta cambia, l'IPSW verrebbe rifatto", salvato != Motore.improntaStrumenti(tool))
    try? originale.write(to: imp, atomically: true, encoding: .utf8)
    v("strumenti rimessi com'erano: l'impronta torna a combaciare", salvato == Motore.improntaStrumenti(tool))

    try? fm.removeItem(at: archivio)
    exit(ok ? 0 : 1)
} }
