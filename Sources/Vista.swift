import SwiftUI
import AppKit

final class Interfaccia: ObservableObject {
    @Published var neveAccesa: Bool { didSet { UserDefaults.standard.set(neveAccesa, forKey: "neve"); neve.accesa = neveAccesa } }
    @Published var registroAperto = false
    @Published var crediti = false
    @Published var visibile = true
    @Published var sopra: String?
    @Published var password = ""
    let neve = Neve()
    init() {
        // Di serie la neve c'è dal 1 dicembre all'Epifania; dopo una scelta manuale vale quella.
        let d = Calendar.current.dateComponents([.month, .day], from: Date())
        let stagione = d.month == 12 || (d.month == 1 && d.day! <= 6)
        let v = UserDefaults.standard.object(forKey: "neve") as? Bool ?? stagione
        neveAccesa = v; neve.accesa = v
    }
}

private let notte = Color(red: 0.035, green: 0.09, blue: 0.17), ambra = Color(red: 1, green: 0.72, blue: 0.36)

struct Bottone: View {
    let id: String, testo: String
    var principale = false
    @ObservedObject var ui: Interfaccia
    let azione: () -> Void
    var body: some View {
        Button { ui.neve.scuoti(id, 1); azione() } label: {
            Text(tr(testo)).font(.system(size: principale ? 17 : 14, weight: principale ? .semibold : .medium))
                .foregroundColor(principale ? notte : .white)
                .padding(.horizontal, principale ? 30 : 18)
                .frame(minWidth: principale ? 230 : 0, minHeight: principale ? 50 : 38)
                .background(RoundedRectangle(cornerRadius: 14, style: .circular)
                    .fill(principale ? ambra : Color.white.opacity(ui.sopra == id ? 0.26 : 0.16)))
                .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .brightness(principale && ui.sopra == id ? 0.06 : 0)
        .onHover { d in if d { ui.sopra = id; ui.neve.scuoti(id, 0.55) } else if ui.sopra == id { ui.sopra = nil } }
        .raccoglieNeve(id)
    }
}

struct Vista: View {
    @ObservedObject var m: Motore
    @ObservedObject var ui: Interfaccia
    @Environment(\.accessibilityReduceMotion) var fermo

    /// 0 = congelato, 1 = disgelato. Guida telefono, colori e neve.
    var disgelo: Double {
        switch m.fase {
        case .attesa, .fallito: if case .normale = m.modo { 1 } else { 0 }
        case .guida: 0.08
        case .lavoro(let p): 0.1 + 0.8 * Double(p.rawValue) / 6
        case .riuscito: 1
        case .benvenuto, .requisiti, .attivazione, .salvataggio, .scarico, .preparazione, .conferma: 0
        case .restore(_, let v): 0.1 + 0.7 * v
        case .ripristinato: 0.7
        }
    }

    var body: some View {
        ZStack {
            sfondo
            neve(dietro: true)
            HStack(spacing: 0) {
                telefono.frame(width: 350)
                VStack(alignment: .leading, spacing: 0) {
                    Spacer(minLength: 0)
                    contenuto
                    Spacer(minLength: 0)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 44)
            }.padding(.top, 34).padding(.bottom, 58)
            VStack { Spacer(); piede }
            VStack { testata; Spacer() }
            neve(dietro: false).allowsHitTesting(false)
        }
        .coordinateSpace(name: "scena")
        .onPreferenceChange(Appoggi.self) { ui.neve.appoggi($0) }
        .foregroundColor(.white)
        .frame(width: 920, height: 620)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 1.6), value: disgelo)
        .sheet(isPresented: $ui.crediti) { crediti }
        .sheet(isPresented: $ui.registroAperto) { registro }
    }

    var sfondo: some View {
        ZStack {
            LinearGradient(colors: [notte, Color(red: 0.09, green: 0.24, blue: 0.38), Color(red: 0.22, green: 0.44, blue: 0.58)], startPoint: .top, endPoint: .bottom)
            LinearGradient(colors: [Color(red: 0.10, green: 0.13, blue: 0.34), Color(red: 0.42, green: 0.25, blue: 0.46), Color(red: 0.80, green: 0.40, blue: 0.33)], startPoint: .top, endPoint: .bottom)
                .opacity(disgelo)
        }
    }

    // Canvas e TimelineView sono macOS 12+: su Big Sur la neve (decorativa) non viene disegnata.
    @ViewBuilder func neve(dietro: Bool) -> some View {
        if #available(macOS 12.0, *) {
            TimelineView(.animation(minimumInterval: 1.0 / 40, paused: !ui.visibile || fermo || m.fase == .lavoro(.pwn))) { t in
                Canvas { g, s in
                    if dietro {
                        ui.neve.calore = disgelo
                        if fermo { ui.neve.posata(s) } else { ui.neve.avanza(t.date.timeIntervalSinceReferenceDate, s) }
                        if !fermo { ui.neve.disegnaFiocchi(&g) }
                    } else { ui.neve.disegnaCumuli(&g) }
                }
            }.accessibilityHidden(true)
        }
    }

    var telefono: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { i in
                Image(nsImage: immagini[i]).resizable().scaledToFit()
                    .opacity(Int((disgelo * 3).rounded()) == i ? 1 : 0)
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 24, y: 14)
        .accessibilityLabel(tr(disgelo > 0.9 ? "iPhone 5s acceso" : "iPhone 5s nel ghiaccio"))
    }

    var testata: some View {
        HStack {
            Spacer()
            if m.demo { Text("DEMO").font(.system(size: 11, weight: .bold)).padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(ambra)).foregroundColor(notte) }
            Button { ui.neveAccesa.toggle() } label: {
                Label(tr(ui.neveAccesa ? "Neve accesa" : "Neve spenta"), systemImage: "snowflake").font(.system(size: 12)).opacity(ui.neveAccesa ? 1 : 0.7)
            }.buttonStyle(.plain).help(tr("Accende o spegne la neve"))
        }.padding(.horizontal, 18).padding(.top, 10)
    }

    var piede: some View {
        HStack(spacing: 18) {
            Button(tr("Registro")) { ui.registroAperto = true }
            Button(tr("Crediti")) { ui.crediti = true }
            Spacer()
        }.buttonStyle(.plain).font(.system(size: 12)).opacity(0.85).padding(.horizontal, 22).padding(.bottom, 32)
    }

    // MARK: Contenuto

    func titolo(_ s: String) -> some View { Text(tr(s)).font(.system(size: 42, weight: .thin)).fixedSize(horizontal: false, vertical: true) }
    func testo(_ s: String) -> some View { Text(tr(s)).font(.system(size: 15)).lineSpacing(3).opacity(0.9).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 420, alignment: .leading) }

    @ViewBuilder var contenuto: some View {
        switch m.fase {
        case .attesa: attesa
        case .guida(let g): guida(g)
        case .lavoro(let p): lavoro(p)
        case .riuscito:
            VStack(alignment: .leading, spacing: 16) {
                titolo(m.avviso == nil ? "Bentornato su iOS \(m.versione)" : "Quasi fatto")
                testo(m.avviso ?? "Il primo sblocco vuole il codice, poi torna anche il Touch ID. Se l'iPhone si spegne, riapri Disgelo.")
                Bottone(id: "ok", testo: "Fine", principale: true, ui: ui) { m.ricomincia() }.padding(.top, 14)
            }
        case .fallito(let e):
            VStack(alignment: .leading, spacing: 16) {
                titolo(m.falliraDowngrade ? "Downgrade non riuscito" : "Non è partito")
                testo(e)
                testo(!m.falliraDowngrade ? "iOS 7 è ancora sull'iPhone: non serve rifare il restore."
                      : m.cancellazioneIniziata ? "L'iPhone è stato cancellato solo in parte e non si avvia. Rimettilo in DFU e rifai il ripristino: non è rovinato."
                      : "Il ripristino non era ancora iniziato: sull'iPhone non è stato cancellato niente.")
                HStack(spacing: 14) {
                    Bottone(id: "riprova", testo: "Riprova", principale: true, ui: ui) { if !m.falliraDowngrade { m.avvia() } else if m.preparato { m.fase = .conferma } else { m.apriDowngrade() } }
                    Bottone(id: "indietro", testo: "Indietro", ui: ui) { m.ricomincia() }
                }.padding(.top, 14)
            }
        case .benvenuto: benvenuto
        case .requisiti: requisiti
        case .attivazione: attivazione
        case .salvataggio:
            VStack(alignment: .leading, spacing: 18) {
                titolo("Copio i dati")
                HStack(spacing: 12) { ProgressView().controlSize(.small); Text(tr("Leggo i dati di attivazione dall'iPhone")).font(.system(size: 16, weight: .semibold)) }
                testo("Bastano pochi secondi. Tieni l'iPhone sbloccato e collegato. Non viene modificato niente.")
            }
        case .scarico(let p, let v):
            VStack(alignment: .leading, spacing: 18) {
                titolo("Scarico iOS da Apple")
                Text(tr(p)).font(.system(size: 16, weight: .semibold))
                barra(v)
                testo("Sono circa 4,5 GB. Se interrompi, la prossima volta riprende da qui.")
                Bottone(id: "annulla", testo: "Interrompi", ui: ui) { m.annulla() }.padding(.top, 14)
            }
        case .preparazione(let p):
            VStack(alignment: .leading, spacing: 18) {
                titolo("Preparo il downgrade")
                HStack(spacing: 12) { ProgressView().controlSize(.small); Text(tr(p)).font(.system(size: 16, weight: .semibold)) }
                testo("L'iPhone non viene toccato. Prima di cancellare qualcosa ti chiedo conferma.")
                Bottone(id: "annulla", testo: "Annulla", ui: ui) { m.annulla() }.padding(.top, 14)
            }
        case .conferma: conferma
        case .restore(let p, let v): ripristino(p, v)
        case .ripristinato:
            VStack(alignment: .leading, spacing: 16) {
                titolo("iOS \(m.versione) è installato")
                testo(m.modo == .assente ? "Aspetto che l'iPhone torni in Recovery." : "Ora accendilo. Ti guido di nuovo nel DFU, come farai a ogni riavvio.")
                Bottone(id: "avvia", testo: "Avvia iOS \(m.versione)", principale: true, ui: ui) { m.avvia() }.padding(.top, 14)
                Bottone(id: "dopo", testo: "Più tardi", ui: ui) { m.ricomincia() }
            }
        }
    }

    // MARK: Downgrade

    func barra(_ v: Double) -> some View {
        HStack(spacing: 14) {
            ProgressView(value: v).accentColor(ambra).frame(width: 330)
            Text("\(Int(v * 100))%").font(.system(size: 15)).cifreFisse().transaction { $0.animation = nil }
        }
    }

    func punto(_ simbolo: String, _ t: String, _ s: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 13) {
            Image(systemName: simbolo).foregroundColor(ambra).font(.system(size: 16)).frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr(t)).font(.system(size: 15, weight: .semibold))
                Text(tr(s)).font(.system(size: 13)).lineSpacing(2).opacity(0.9).fixedSize(horizontal: false, vertical: true)
            }
        }.accessibilityElement(children: .combine)
    }

    var benvenuto: some View {
        VStack(alignment: .leading, spacing: 13) {
            titolo("Prima di iniziare")
            punto("trash", "L'iPhone viene cancellato", "Fai un backup se ti serve. I backup di iOS più recenti non si possono ripristinare su iOS 7.")
            punto("cable.connector", "A ogni riavvio serve il Mac", "Se si spegne o si scarica, resta in Recovery finché non lo riaccendi con Disgelo. Fino ad allora niente chiamate né sveglie.")
            punto("lock.open", "All'inizio serve il jailbreak", "Una volta sola, per copiare i dati che attivano iOS 7. Ti spiego come.")
            punto("person.crop.circle.badge.xmark", "Esci da iCloud", "Prima disattiva Trova il mio iPhone nelle Impostazioni.")
            punto("exclamationmark.shield", "Non usarlo come telefono principale", "iOS 7 non riceve aggiornamenti di sicurezza e molte app non funzionano più. Il metodo non è ufficiale e non ha garanzie.")
            punto("arrow.uturn.backward", "Si può tornare indietro", "In Recovery, il Finder può reinstallare iOS 12.5.8 finché Apple lo firma.")
            HStack(spacing: 14) {
                Bottone(id: "capito", testo: "Ho capito, continua", principale: true, ui: ui) { m.apriDowngrade() }
                Bottone(id: "indietro", testo: "Indietro", ui: ui) { m.ricomincia() }
            }.padding(.top, 8)
        }.frame(maxWidth: 480, alignment: .leading)
    }

    func passo(_ n: Int, _ s: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 13) {
            Text("\(n)").font(.system(size: 20, weight: .light)).foregroundColor(ambra).frame(width: 18)
            Text(tr(s)).font(.system(size: 15)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
    }

    var attivazione: some View {
        let acceso = { if case .normale = m.modo { true } else { false } }()
        let pronto = (acceso || m.demo) && !ui.password.isEmpty
        return VStack(alignment: .leading, spacing: 14) {
            titolo("Dati di attivazione")
            testo("iOS 7 non riesce più ad attivarsi da solo. Copio dall'iPhone i dati che ha già.")
            passo(1, "Con l'iPhone attivato, fai il jailbreak alla versione di iOS che c'è adesso.")
            passo(2, "Installa OpenSSH da Cydia o Sileo. Con checkra1n non serve: è già incluso.")
            passo(3, "Collega l'iPhone acceso e sbloccato, poi scrivi la password di root. Se non l'hai mai cambiata è “alpine”.")
            SecureField(tr("Password di root"), text: $ui.password, onCommit: { if pronto { salva() } }).textFieldStyle(.roundedBorder).font(.system(size: 15)).frame(width: 230).padding(.leading, 31)
            if !acceso && !m.demo { testo("Ora non vedo l'iPhone acceso. Collegalo e sbloccalo.") }
            HStack(spacing: 14) {
                Bottone(id: "salva", testo: "Copia i dati", principale: true, ui: ui) { salva() }.disabled(!pronto).opacity(pronto ? 1 : 0.45)
                Bottone(id: "guida", testo: "Guida al jailbreak", ui: ui) { NSWorkspace.shared.open(URL(string: "https://ios.cfw.guide")!) }
            }.padding(.top, 8)
            if !m.datiAttivazione {
                Bottone(id: "salta-attivazione", testo: "Procedi senza questi dati", ui: ui) { ui.password = ""; m.saltaAttivazione() }
            }
            Bottone(id: "indietro", testo: "Indietro", ui: ui) { ui.password = ""; m.apriDowngrade() }
        }
    }
    func salva() { let p = ui.password; ui.password = ""; m.salvaAttivazione(password: p) }

    var requisiti: some View {
        VStack(alignment: .leading, spacing: 14) {
            titolo("Downgrade a iOS \(m.versione)")
            // Se manca quasi tutto lo spazio serve all'elenco.
            if m.requisiti.filter({ !$0.ok }).count < 4 { testo("Cancella tutto l'iPhone e reinstalla iOS \(m.versione) con codice e Touch ID funzionanti.") }
            VStack(alignment: .leading, spacing: 7) {
                ForEach(m.requisiti) { r in
                    HStack(alignment: .firstTextBaseline, spacing: 11) {
                        Image(systemName: r.ok ? "checkmark.circle.fill" : "exclamationmark.circle").foregroundColor(r.ok ? ambra : .white).frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tr(r.testo)).font(.system(size: 15, weight: r.ok ? .regular : .semibold))
                            if !r.ok { Text(tr(r.aiuto)).font(.system(size: 13)).opacity(0.85).fixedSize(horizontal: false, vertical: true) }
                        }
                        if !r.ok {
                            Spacer(minLength: 0)
                            switch r.id {
                            case "attivazione": Button(tr("Copia…")) { m.fase = .attivazione }.disabled(m.bersaglio == nil)
                            case "ipsw":
                                Button(tr("Scarica")) { m.scaricaIPSW() }
                                Button(tr("Li ho già…")) { scegliIPSW() }
                            case "rosetta": Button(tr("Installa…")) { installaRosetta() }
                            default: EmptyView()
                            }
                        }
                    }
                }
            }.frame(maxWidth: 430, alignment: .leading)
            if m.versioniDisponibili.count > 1 {
                VStack(alignment: .leading, spacing: 3) {
                    Text(tr("Versione di iOS da installare")).font(.system(size: 15))
                    Picker("", selection: $m.versioneScelta) {
                        ForEach(m.versioniDisponibili, id: \.self) { v in Text("iOS \(v)").tag(v) }
                    }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 220, alignment: .leading)
                    Text(tr("Il 7.0.6 è l'ultima versione a 32 bit; tieni il 7.0 per confronto.")).font(.system(size: 13)).opacity(0.85).fixedSize(horizontal: false, vertical: true)
                }.padding(.top, 2)
            }
            Toggle(isOn: $m.jailbreak) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Installa il jailbreak (Cydia)")).font(.system(size: 15))
                    Text(tr("Mette Cydia nell'IPSW con l'untether di evasi0n7. Facoltativo.")).font(.system(size: 13)).opacity(0.85).fixedSize(horizontal: false, vertical: true)
                }
            }.toggleStyle(.checkbox).padding(.top, 2)
            HStack(spacing: 14) {
                Bottone(id: "prepara", testo: "Prepara", principale: true, ui: ui) { m.preparaDowngrade() }
                    .disabled(!m.tuttoPronto).opacity(m.tuttoPronto ? 1 : 0.45)
                Bottone(id: "indietro", testo: "Indietro", ui: ui) { m.ricomincia() }
            }.padding(.top, 10)
        }
    }

    var conferma: some View {
        VStack(alignment: .leading, spacing: 16) {
            titolo("Tutto pronto")
            testo("Da qui in poi l'iPhone viene cancellato: foto, app, impostazioni e jailbreak. Non si può annullare.")
            testo("Ci vogliono circa 10 minuti. Tieni il cavo collegato e il Mac aperto.")
            Bottone(id: "cancella", testo: "Cancella e installa iOS \(m.versione)", principale: true, ui: ui) { if confermaCancellazione() { m.ripristina() } }.padding(.top, 14)
            Bottone(id: "indietro", testo: "Non ora", ui: ui) { m.ricomincia() }
        }
    }

    func ripristino(_ p: String, _ v: Double) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            titolo("Installo iOS \(m.versione)")
            Text(tr(p)).font(.system(size: 16, weight: .semibold)).transaction { $0.animation = nil }
            barra(v)
            testo("Non staccare il cavo e non chiudere il Mac. L'iPhone può riavviarsi e mostrare del testo: è normale.")
            if m.fermoDaMinuti >= 3 { testo("Nessuna novità da \(m.fermoDaMinuti) minuti. Aspetta ancora: se superi i 15, copia il Registro prima di uscire.") }
        }
    }

    func confermaCancellazione() -> Bool {
        if m.demo { return true }
        let a = NSAlert(); a.alertStyle = .critical
        a.messageText = tr("Cancellare tutto l'iPhone 5s?")
        a.informativeText = tr("Verrà installato iOS \(m.versione). I dati che contiene adesso non si possono recuperare.")
        a.addButton(withTitle: tr("Annulla"))
        let b = a.addButton(withTitle: tr("Cancella e installa")); b.hasDestructiveAction = true
        return a.runModal() == .alertSecondButtonReturn
    }

    func scegliIPSW() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = true; p.allowsMultipleSelection = true
        p.message = tr("Scegli i due IPSW, o la cartella che li contiene")
        p.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        guard p.runModal() == .OK, !p.urls.isEmpty else { return }
        m.scegliIPSW(p.urls)
        if !m.ciSonoIPSW {
            let a = NSAlert(); a.messageText = tr("Non ho trovato i due IPSW")
            a.informativeText = tr("Servono, con questi nomi:\n\(m.nomeIOS7)\n\(Motore.nomeIOS12)"); a.runModal()
        }
    }

    var attesa: some View {
        let (t, d, b): (String, String, String?) = {
            if !m.avviabile {
                switch m.modo {
                case .assente: return ("Collega l'iPhone 5s", "Disgelo riporta l'iPhone 5s, GSM o Global, a iOS 7.0.6: codice e Touch ID funzionanti, jailbreak con Cydia se lo vuoi. Collegalo al Mac con il cavo USB.", nil)
                case .normale(let v): return ("iPhone 5s trovato", "Ha iOS \(v). Ti accompagno passo per passo nel downgrade a iOS \(m.versione). Prima di cancellare qualcosa ti chiedo conferma.", nil)
                case .recovery, .dfu: return ("iPhone 5s trovato", "È in Recovery o in DFU. Se devi ancora copiare i dati di attivazione, prima accendilo normalmente.", nil)
                case .altro: break
                }
            }
            switch m.modo {
            case .assente: return ("Collega l'iPhone 5s", "Usa il cavo USB. Se lo schermo è nero, tieni premuti Power e Home finché si accende.", nil)
            case .normale(let v): return ("iOS \(v) è acceso", "Non c'è niente da fare. Riavvialo solo se ti serve: dovrai rimetterlo in DFU.", "Riavvia iOS \(m.versione)")
            case .recovery: return ("È congelato in Recovery", "È normale dopo uno spegnimento. Ti guido nel DFU, poi il resto è automatico.", "Avvia iOS \(m.versione)")
            case .dfu: return ("È già in DFU", "Puoi lasciare i tasti. Il resto è automatico.", "Avvia iOS \(m.versione)")
            case .altro: return ("Avvio rimasto a metà", "Tieni premuti Power e Home finché vedi la schermata di Recovery, poi riprova.", nil)
            }
        }()
        return VStack(alignment: .leading, spacing: 16) {
            titolo(t); testo(d)
            if let b { Bottone(id: "avvia", testo: b, principale: true, ui: ui) { m.avvia() }.padding(.top, 18) }
            if !m.avviabile {
                let c = m.bersaglio != nil && m.modo != .assente
                Bottone(id: "inizia", testo: c ? "Inizia" : "Scopri come funziona", principale: true, ui: ui) { m.fase = .benvenuto }.padding(.top, 18)
            } else {
                HStack(spacing: 14) {
                    Bottone(id: "controlla", testo: "Controlla i file", ui: ui) { m.controlla() }
                    Bottone(id: "downgrade", testo: "Rifai il downgrade…", ui: ui) { m.fase = .benvenuto }
                }.padding(.top, 14)
            }
            if let v = m.verifica { testo(v) }
        }
    }

    func guida(_ g: Guida) -> some View {
        let (t, d, n): (String, String, String) = {
            switch g {
            case .preparati(let i): ("Prepara le dita", "Fra poco terrai premuti insieme due tasti: Power, sul bordo in alto, e Home, quello rotondo sotto lo schermo. Un suono ti dirà quando iniziare.", i > 0 ? "\(i)" : "")
            case .entrambi(let i): ("Tieni premuti Power e Home", "Continua anche quando lo schermo si spegne. Al prossimo suono lascerai solo Power.", "\(i)")
            case .soloHome: ("Lascia Power, tieni Home", "Non lasciare Home finché non te lo dico. Lo schermo resta nero: è giusto così.", "")
            }
        }()
        let attesa: Bool = { if case .soloHome = g { return true } else { return false } }()
        return VStack(alignment: .leading, spacing: 14) {
            titolo(t); testo(d)
            if !n.isEmpty {
                Text(n).font(.system(size: 110, weight: .ultraLight)).cifreFisse().foregroundColor(ambra)
                    .transizioneNumerica().animation(.snappy(duration: 0.35), value: n)
            }
            else if attesa { ProgressView().controlSize(.large).padding(.vertical, 38) }
            else { Color.clear.frame(height: 131) } // pausa iniziale: spazio riservato, niente numero
            Bottone(id: "annulla", testo: "Annulla", ui: ui) { m.annulla() }
        }
    }

    func lavoro(_ p: Passo) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            titolo("Si sta sciogliendo")
            testo(p == .dfu ? "Controllo i file di avvio." : p == .avvio ? "Sull'iPhone scorre del testo bianco: è normale, può volerci qualche minuto." : "Puoi lasciare i tasti. Non staccare il cavo.")
            VStack(alignment: .leading, spacing: 11) {
                ForEach(Passo.allCases, id: \.rawValue) { q in
                    HStack(spacing: 11) {
                        Group {
                            if q.rawValue < p.rawValue { Image(systemName: "checkmark.circle.fill").foregroundColor(ambra) }
                            else if q == p { ProgressView().controlSize(.small) }
                            else { Image(systemName: "circle").opacity(0.5) }
                        }.frame(width: 20)
                        Text(tr(q.nome)).font(.system(size: 15, weight: q == p ? .semibold : .regular)).opacity(q.rawValue > p.rawValue ? 0.65 : 1)
                    }
                }
            }.padding(.top, 4)
        }
    }

    // MARK: Fogli

    var registro: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("Registro")).font(.title2)
            ScrollView {
                Text(m.registro.isEmpty ? tr("Ancora niente da mostrare.") : trRegistro(m.registro.joined(separator: "\n")))
                    .font(.system(size: 11, design: .monospaced)).testoSelezionabile().frame(maxWidth: .infinity, alignment: .leading)
            }.frame(width: 640, height: 340)
            HStack {
                Button(tr("Copia")) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(trRegistro(m.registroCondivisibile), forType: .string) }
                Text(tr("La copia non contiene i codici del tuo iPhone.")).font(.system(size: 11)).foregroundColor(.secondary)
                Spacer()
                Button(tr("Chiudi")) { ui.registroAperto = false }.keyboardShortcut(.defaultAction)
            }
        }.padding(22)
    }

    var crediti: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Disgelo").font(.system(size: 30, weight: .thin))
            Text(tr(creditiItaliano)).font(.system(size: 13)).lineSpacing(3)
            HStack { Spacer(); Button(tr("Chiudi")) { ui.crediti = false }.keyboardShortcut(.defaultAction) }
        }.padding(26).frame(width: 450)
    }

    func installaRosetta() {
        let cmd = FileManager.default.temporaryDirectory.appendingPathComponent("Rosetta.command")
        do {
            try "#!/bin/zsh\nsoftwareupdate --install-rosetta\necho\necho 'OK > Disgelo'\n".write(to: cmd, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: cmd.path)
            NSWorkspace.shared.open(cmd)
        } catch { m.scrivi("Terminale non aperto: \(error.localizedDescription)") }
        m.rosetta = nil
    }
}

let immagini: [NSImage] = (0..<4).map { i in Bundle.main.url(forResource: "\(i)", withExtension: "png").flatMap { NSImage(contentsOf: $0) } ?? NSImage() }

// MARK: - Compatibilità Big Sur
// Rifiniture introdotte dopo macOS 11: dove mancano, la vista resta semplicemente invariata.
extension View {
    /// monospacedDigit() è macOS 12+.
    @ViewBuilder func cifreFisse() -> some View {
        if #available(macOS 12.0, *) { monospacedDigit() } else { self }
    }
    /// textSelection(.enabled) è macOS 12+.
    @ViewBuilder func testoSelezionabile() -> some View {
        if #available(macOS 12.0, *) { textSelection(.enabled) } else { self }
    }
    /// contentTransition(.numericText) è macOS 13+.
    @ViewBuilder func transizioneNumerica() -> some View {
        if #available(macOS 13.0, *) { contentTransition(.numericText(countsDown: true)) } else { self }
    }
}
