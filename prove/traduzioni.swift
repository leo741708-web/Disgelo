import Foundation
// Prova della copertura delle traduzioni.
//   Uso: traduzioni <radice del repo>
// Legge i sorgenti e prepara.sh al momento, invece di tenere un elenco a parte che
// invecchia: ogni stringa nuova entra nella prova da sola. Cerca le frasi mostrate
// all'utente - tr("..."), scrivi("...") e le fasi "@@ ..." di prepara.sh - e segnala
// quelle che inglese() restituisce identiche, cioe' che un utente inglese vedrebbe
// in italiano. Cosi' sono saltate fuori le nove che mancavano nella build 32.

/// I gruppi catturati da un'espressione regolare su tutto il testo.
func catture(_ testo: String, _ schema: String) -> [String] {
    guard let re = try? NSRegularExpression(pattern: schema, options: .dotMatchesLineSeparators) else { return [] }
    return re.matches(in: testo, range: NSRange(testo.startIndex..., in: testo))
        .compactMap { Range($0.range(at: 1), in: testo).map { String(testo[$0]) } }
}

@main enum Prova {
    static func main() {
        setvbuf(stdout, nil, _IOLBF, 0)
        let a = CommandLine.arguments
        let radice = a.count > 1 ? a[1] : FileManager.default.currentDirectoryPath
        var frasi = Set<String>(), saltate = 0

        // Dai sorgenti: quello che si mostra e quello che finisce nel registro.
        let sorgenti = (try? FileManager.default.contentsOfDirectory(atPath: radice + "/Sources")) ?? []
        for f in sorgenti where f.hasSuffix(".swift") {
            guard let t = try? String(contentsOfFile: radice + "/Sources/" + f, encoding: .utf8) else { continue }
            for schema in [#"\btr\("((?:[^"\\]|\\.)*)"\)"#, #"\bscrivi\("((?:[^"\\]|\\.)*)"\)"#] {
                for s in catture(t, schema) {
                    // Le frasi con una parte variabile si controllano a pezzi: qui si salta il letterale.
                    if s.contains("\\") { saltate += 1; continue }
                    if !s.trimmingCharacters(in: .whitespaces).isEmpty { frasi.insert(s) }
                }
            }
        }

        // Da prepara.sh: le fasi che l'app mostra mentre lo script lavora.
        if let t = try? String(contentsOfFile: radice + "/Script/prepara.sh", encoding: .utf8) {
            // $ver e' la versione iOS scelta: l'unica in uso e' la 7.0.6.
            for s in catture(t, #"echo "@@ ([^"]+)""#) {
                frasi.insert(s.replacingOccurrences(of: "$ver", with: "7.0.6"))
            }
        }

        guard !frasi.isEmpty else { print("  NO  non ho trovato nessuna frase: sorgenti al posto giusto?"); exit(1) }
        let senza = frasi.filter { inglese($0) == $0 }.sorted()
        print("  \(frasi.count) frasi controllate, \(saltate) con parti variabili saltate")
        for s in senza { print("  NO  senza traduzione: \(s)") }
        if senza.isEmpty { print("  ok  tutte tradotte") }
        exit(senza.isEmpty ? 0 : 1)
    }
}
