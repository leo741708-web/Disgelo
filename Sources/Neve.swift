import SwiftUI

/// Posizione dei bottoni nella finestra: sono gli appoggi su cui si ferma la neve.
struct Appoggi: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) { value.merge(nextValue()) { $1 } }
}
extension View {
    func raccoglieNeve(_ id: String) -> some View {
        background(GeometryReader { g in Color.clear.preference(key: Appoggi.self, value: [id: g.frame(in: .named("scena"))]) })
    }
}

final class Neve {
    struct Fiocco { var x, y, vx, vy, r, fase: Double; var grumo = false }

    final class Cumulo {
        static let passo = 3.0
        var rett: CGRect
        let raggio, massimo: Double
        var h: [Double]
        init(_ r: CGRect, raggio: Double, massimo: Double) {
            rett = r; self.raggio = raggio; self.massimo = massimo
            h = Array(repeating: 0, count: max(3, Int(r.width / Self.passo) + 1))
        }
        func x(_ i: Int) -> Double { rett.minX + Double(i) / Double(h.count - 1) * rett.width }
        func indice(_ x: Double) -> Int { min(h.count - 1, max(0, Int(((x - rett.minX) / rett.width * Double(h.count - 1)).rounded()))) }
        /// Il bordo superiore segue gli angoli arrotondati del bottone.
        func base(_ i: Int) -> Double {
            let d = min(x(i) - rett.minX, rett.maxX - x(i))
            guard d < raggio else { return rett.minY }
            let k = raggio - d
            return rett.minY + raggio - (max(0, raggio * raggio - k * k)).squareRoot()
        }
        func tetto(_ i: Int) -> Double {
            guard raggio > 0 else { return massimo }
            let d = min(x(i) - rett.minX, rett.maxX - x(i))
            return massimo * min(1, (max(0, d) / 26)).squareRoot()
        }
    }

    private(set) var fiocchi: [Fiocco] = []
    private(set) var cumuli: [String: Cumulo] = [:]
    private var ultimo: Double?
    private var area = CGSize.zero
    private var tempo = 0.0
    var accesa = true
    var calore = 0.0          // 0 gelo, 1 disgelo: la neve si scioglie

    func appoggi(_ r: [String: CGRect]) {
        for k in cumuli.keys where k != "suolo" && r[k] == nil { cumuli[k] = nil }
        for (k, q) in r where q.width > 20 {
            if let c = cumuli[k], abs(c.rett.width - q.width) < 1 { c.rett = q }
            else { cumuli[k] = Cumulo(q, raggio: 14, massimo: 12) }
        }
    }

    /// Il bottone si scrolla di dosso la neve quando ci passi sopra o lo premi.
    func scuoti(_ id: String, _ quota: Double) {
        guard let c = cumuli[id] else { return }
        for i in c.h.indices {
            let via = c.h[i] * quota
            c.h[i] -= via
            if via > 0.8, i % 3 == 0 {
                fiocchi.append(Fiocco(x: c.x(i), y: c.base(i) - c.h[i] - 3, vx: .random(in: -45...45), vy: .random(in: -70 ... -10),
                                      r: .random(in: 1.2...2.6), fase: 0, grumo: true))
            }
        }
    }

    func avanza(_ ora: Double, _ s: CGSize) {
        if s != area {
            area = s
            cumuli["suolo"] = Cumulo(CGRect(x: 0, y: s.height, width: s.width, height: 1), raggio: 0, massimo: 22)
        }
        let dt = min(0.1, max(0, ora - (ultimo ?? ora))); ultimo = ora
        guard dt > 0 else { return }
        tempo += dt

        let voluti = accesa ? Int(Double(s.width * s.height) / 3300 * (1 - 0.8 * calore)) : 0
        let vivi = fiocchi.lazy.filter { !$0.grumo }.count
        if vivi < voluti {
            let primaVolta = vivi == 0 && tempo < 1
            for _ in 0..<(primaVolta ? voluti : 1) {
                let r = pow(Double.random(in: 0...1), 2) * 2.2 + 0.9
                fiocchi.append(Fiocco(x: .random(in: -20...s.width + 20), y: primaVolta ? .random(in: -20...s.height) : -6,
                                      vx: 0, vy: 20 + r * 17, r: r, fase: .random(in: 0...6.28)))
            }
        }

        let vento = sin(tempo * 0.23) * 9
        fiocchi = fiocchi.compactMap { f in
            var f = f; let y0 = f.y
            if f.grumo { f.vy += 420 * dt; f.x += f.vx * dt }
            else { f.x += (vento + sin(tempo * 1.1 + f.fase) * 9) * dt }
            f.y += f.vy * dt
            for c in cumuli.values where f.x >= c.rett.minX && f.x <= c.rett.maxX {
                let i = c.indice(f.x), cima = c.base(i) - c.h[i]
                if y0 <= cima + 1, f.y >= cima, !(f.grumo && f.vy < 0) {
                    // Una parte passa davanti, così anche i bottoni riparati si imbiancano.
                    if c.raggio > 0, .random(in: 0...1) > 0.6 { f.y = max(f.y, cima + 2); break }
                    let q = f.r * f.r * 8 / Cumulo.passo * (1 - calore)
                    for (d, p) in [(-3, 0.08), (-2, 0.14), (-1, 0.18), (0, 0.2), (1, 0.18), (2, 0.14), (3, 0.08)] where c.h.indices.contains(i + d) {
                        c.h[i + d] = min(c.tetto(i + d), c.h[i + d] + q * p)
                    }
                    return nil
                }
            }
            return f.y > s.height + 8 || (!accesa && !f.grumo && f.y < 0) ? nil : f
        }

        for c in cumuli.values {
            // La neve scivola verso i punti più bassi finché il pendio non è dolce.
            for i in 0..<(c.h.count - 1) {
                let a = c.base(i) - c.h[i], b = c.base(i + 1) - c.h[i + 1], d = a - b
                if abs(d) > 1.6 {
                    let m = (abs(d) - 1.6) * 0.25
                    if d > 0 { let q = min(m, c.h[i + 1]); c.h[i + 1] -= q; c.h[i] = min(c.tetto(i), c.h[i] + q) }
                    else { let q = min(m, c.h[i]); c.h[i] -= q; c.h[i + 1] = min(c.tetto(i + 1), c.h[i + 1] + q) }
                }
            }
            // Il peso la compatta: arrotonda le punte.
            let v = c.h, k = min(0.5, dt * 1.6)
            for i in 1..<(v.count - 1) { c.h[i] = min(c.tetto(i), v[i] + ((v[i-1] + v[i+1]) / 2 - v[i]) * k) }
            let sciolta = (accesa ? 0 : 5) + calore * 2.4
            if sciolta > 0 { for i in c.h.indices { c.h[i] = max(0, c.h[i] - sciolta * dt) } }
        }
    }

    /// Con "Riduci movimento" la neve è già posata e ferma.
    func posata(_ s: CGSize) {
        if s != area { area = s; cumuli["suolo"] = Cumulo(CGRect(x: 0, y: s.height, width: s.width, height: 1), raggio: 0, massimo: 22) }
        for c in cumuli.values { for i in c.h.indices {
            c.h[i] = accesa ? c.tetto(i) * (0.62 + 0.16 * sin(Double(i) * 0.21) + 0.1 * sin(Double(i) * 0.083 + 1)) * (1 - calore) : 0
        } }
    }

    @available(macOS 12.0, *)
    func disegnaFiocchi(_ g: inout GraphicsContext) {
        for f in fiocchi where !f.grumo {
            g.fill(Path(ellipseIn: CGRect(x: f.x - f.r, y: f.y - f.r, width: f.r * 2, height: f.r * 2)), with: .color(.white.opacity(0.25 + f.r * 0.2)))
        }
    }

    @available(macOS 12.0, *)
    func disegnaCumuli(_ g: inout GraphicsContext) {
        for c in cumuli.values where c.h.contains(where: { $0 > 0.4 }) {
            var p = Path()
            let cima = c.h.indices.map { CGPoint(x: c.x($0), y: c.base($0) - c.h[$0]) }
            p.move(to: CGPoint(x: cima[0].x, y: c.base(0) + 0.5)); p.addLine(to: cima[0])
            for i in 1..<cima.count {
                p.addQuadCurve(to: CGPoint(x: (cima[i-1].x + cima[i].x) / 2, y: (cima[i-1].y + cima[i].y) / 2), control: cima[i-1])
            }
            p.addLine(to: cima.last!)
            // Bordo inferiore: ricade un poco sul bottone, con un'ondulazione stabile.
            for i in c.h.indices.reversed() {
                let giu = min(3.5, c.h[i] * 0.4) * (0.6 + 0.4 * sin(Double(i) * 0.55))
                p.addLine(to: CGPoint(x: c.x(i), y: c.base(i) + giu))
            }
            p.closeSubpath()
            let y = c.rett.minY
            g.drawLayer { l in
                l.addFilter(.shadow(color: Color(red: 0.05, green: 0.15, blue: 0.3).opacity(0.35), radius: 2, y: 1.5))
                l.fill(p, with: .linearGradient(Gradient(colors: [.white, Color(red: 0.80, green: 0.89, blue: 0.97)]),
                                                startPoint: CGPoint(x: 0, y: y - c.massimo), endPoint: CGPoint(x: 0, y: y + 5)))
            }
        }
        for f in fiocchi where f.grumo {
            g.fill(Path(ellipseIn: CGRect(x: f.x - f.r, y: f.y - f.r, width: f.r * 2, height: f.r * 2)), with: .color(.white))
        }
    }
}
