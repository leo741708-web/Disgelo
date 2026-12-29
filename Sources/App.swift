import SwiftUI
import AppKit

@MainActor final class Delegato: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let ui = Interfaccia()
    let motore = Motore(demo: CommandLine.arguments.contains("--demo"))
    var finestra: NSWindow!

    func applicationDidFinishLaunching(_ n: Notification) {
        let menu = NSMenu(), voce = NSMenuItem(), sub = NSMenu()
        sub.addItem(withTitle: tr("Nascondi Disgelo"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        sub.addItem(withTitle: tr("Esci da Disgelo"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        voce.submenu = sub; menu.addItem(voce); NSApp.mainMenu = menu

        finestra = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 920, height: 620),
                            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        finestra.title = "Disgelo"; finestra.titleVisibility = .hidden; finestra.titlebarAppearsTransparent = true
        finestra.isReleasedWhenClosed = false; finestra.delegate = self
        let vista = NSHostingView(rootView: Vista(m: motore, ui: ui))
        // Rifiniture disponibili solo su macOS recenti: su Catalina il comportamento predefinito va bene.
        if #available(macOS 13.0, *) { vista.sizingOptions = [] }
        if #available(macOS 13.3, *) { vista.safeAreaRegions = [] }
        finestra.contentView = vista
        finestra.setContentSize(NSSize(width: 920, height: 620)); finestra.center()
        finestra.makeKeyAndOrderFront(nil)
        if #available(macOS 14.0, *) { NSApp.activate() } else { NSApp.activate(ignoringOtherApps: true) }
        istantanee()
    }

    func windowDidChangeOcclusionState(_ n: Notification) {
        // Finestra coperta: la neve si ferma e non consuma. Con --neve-sempre no (serve alle prove).
        ui.visibile = finestra.occlusionState.contains(.visible) || CommandLine.arguments.contains("--neve-sempre")
        if CommandLine.arguments.contains("--traccia") { print("visibile:", finestra.occlusionState.contains(.visible)) }
    }
    /// La finestra si chiude solo uscendo: così un ripristino non resta mai senza finestra.
    func windowShouldClose(_ s: NSWindow) -> Bool { NSApp.terminate(nil); return false }
    func applicationWillTerminate(_ n: Notification) { Figli.fermaTutti() }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply {
        guard motore.lavoro != nil, !motore.demo else { return .terminateNow }
        let a = NSAlert(), d = motore.falliraDowngrade
        if case .restore = motore.fase {
            a.alertStyle = .critical; a.messageText = tr("L'iPhone è in fase di ripristino")
            a.informativeText = tr("Se esci ora iOS resta installato a metà, l'iPhone non si avvia e dovrai ripetere il ripristino da capo.")
        } else {
            a.messageText = tr(d ? "Il downgrade è in corso" : "L'avvio è in corso")
            a.informativeText = tr(d ? "L'iPhone non è ancora stato cancellato. Se esci dovrai ricominciare."
                : "Se esci ora l'iPhone resta a metà e dovrai rimetterlo in DFU. iOS 7 non si cancella.")
        }
        a.addButton(withTitle: tr("Continua")); a.addButton(withTitle: tr("Esci lo stesso"))
        return a.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }

    /// Solo per le prove: --demo --istantanee <cartella> salva la finestra nei vari stati ed esce.
    private func istantanee() {
        let a = CommandLine.arguments
        guard motore.demo, let i = a.firstIndex(of: "--istantanee"), i + 1 < a.count else { return }
        let dir = URL(fileURLWithPath: a[i + 1])
        ui.visibile = true
        Task {
            @MainActor func scatta(_ n: String) {
                let v = finestra.contentView!, r = v.bitmapImageRepForCachingDisplay(in: v.bounds)!
                v.cacheDisplay(in: v.bounds, to: r)
                try? r.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(n + ".png"))
            }
            @MainActor func dormi(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
            await dormi(20); scatta("1-attesa")
            motore.avvia(); await dormi(4); scatta("2-guida")
            while true { if case .lavoro(.albero) = motore.fase { break }; await dormi(0.2) }
            await dormi(1.8); scatta("3-lavoro")
            while motore.fase != .riuscito { await dormi(0.2) }
            await dormi(3); scatta("4-riuscito")
            motore.fase = .fallito("Il DFU non è partito. Lascia i tasti e riprova: Power si rilascia al suono, Home resta premuto.")
            motore.modo = .recovery; await dormi(3); scatta("5-fallito")
            motore.avviabile = false; motore.modo = .normale(ios: "12.5.8"); motore.ricomincia(); await dormi(3); scatta("6-nuovo")
            motore.fase = .benvenuto; await dormi(2); scatta("7-benvenuto")
            motore.apriDowngrade(); await dormi(2); scatta("8-requisiti")
            let aiuti = ["Usa un cavo USB collegato direttamente al Mac.", "Scollega l'altro dispositivo: così non può essere cancellato per errore.", "Servono per attivare iOS 7. Si copiano una volta sola dall'iPhone con jailbreak.", "Circa 4,5 GB, direttamente da Apple.", "Libera spazio sul disco.", "Collega l'alimentatore: il Mac non deve spegnersi durante il ripristino."]
            motore.requisiti = zip(motore.requisiti, aiuti).map { Requisito(id: $0.id, testo: $0.testo, ok: false, aiuto: $1) } + [Requisito(id: "rosetta", testo: "Rosetta", ok: false, aiuto: "Un componente gratuito di Apple, necessario ad alcuni strumenti.")]
            await dormi(1); scatta("8b-tutto-manca")
            motore.fase = .attivazione; await dormi(2); scatta("9-attivazione")
            motore.salvaAttivazione(password: "demo"); while motore.lavoro != nil { await dormi(0.2) }
            motore.scaricaIPSW(); await dormi(1.5); scatta("10-scarico"); while motore.lavoro != nil { await dormi(0.2) }
            motore.preparaDowngrade(); while motore.lavoro != nil { await dormi(0.2) }
            await dormi(2); scatta("11-conferma")
            motore.ripristina()
            while true { if case .restore(_, let v) = motore.fase, v > 0.2 { break }; await dormi(0.1) }
            await dormi(1.2); scatta("12-restore")
            while motore.fase != .ripristinato { await dormi(0.2) }
            await dormi(3); scatta("13-ripristinato")
            motore.falliraDowngrade = true; motore.cancellazioneIniziata = true
            motore.fase = .fallito("Il ripristino si è interrotto: ERROR: Unable to restore device"); await dormi(3); scatta("14-fallito-restore")
            NSApp.terminate(nil)
        }
    }
}

@main enum Avvio {
    @MainActor static func main() {
        let app = NSApplication.shared, d = Delegato()
        app.delegate = d; app.setActivationPolicy(.regular)
        withExtendedLifetime(d) { app.run() }
    }
}
