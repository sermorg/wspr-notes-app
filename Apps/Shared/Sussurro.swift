import SwiftUI

struct Sussurro: View {
    let gravando: Bool
    var sobrePapelClaro = false
    @Environment(\.colorScheme) private var esquema
    @Environment(\.accessibilityReduceMotion) private var reduzirMovimento
    @State private var inicio = Date.now

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduzirMovimento || !gravando)) { contexto in
            let tempo = max(0, contexto.date.timeIntervalSince(inicio))
            Canvas { contexto, tamanho in
                let meio = tamanho.height / 2
                let escala = tamanho.width / 730
                let cor: Color = esquema == .dark && !sobrePapelClaro ? .primary : .black
                let pontos: [(CGFloat, CGFloat)] = [
                    (236, 0), (282, -48), (374, 48), (466, -132),
                    (558, 132), (650, -48), (742, 48), (788, 0)
                ]
                let onda = pontos.enumerated().map { indice, ponto in
                    let amplitude = !gravando ? 0.25 : reduzirMovimento ? 0.55 :
                        0.70 + 0.30 * sin(tempo * (5 + Double(indice / 2)) + Double(indice / 2))
                    return CGPoint(x: (ponto.0 - 147) * escala,
                                   y: meio + ponto.1 / 150 * meio * amplitude)
                }
                var linha = Path()
                linha.move(to: CGPoint(x: 0, y: meio))
                linha.addLine(to: onda[0])
                for (anterior, atual) in zip(onda, onda.dropFirst()) {
                    let alca = (atual.x - anterior.x) * 0.52
                    linha.addCurve(to: atual,
                                   control1: CGPoint(x: anterior.x + alca, y: anterior.y),
                                   control2: CGPoint(x: atual.x - alca, y: atual.y))
                }
                linha.addLine(to: CGPoint(x: tamanho.width, y: meio))
                contexto.stroke(linha, with: .color(cor),
                                style: StrokeStyle(lineWidth: max(1, tamanho.width * 0.012), lineCap: .round))
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}

#if os(macOS)
struct SussurroNotch: View {
    var ativo = false
    @Environment(\.accessibilityReduceMotion) private var reduzirMovimento

    private static let pontos: [(x: CGFloat, desvio: CGFloat)] = [
        (0.65, 0), (3.15, 0), (4.55, -0.66), (6.40, 1.20),
        (8.85, -2.35), (10.95, 1.78), (13.15, -0.76), (14.85, 0), (17.35, 0)
    ]
    private static let quadros: [[CGFloat]] = [
        [1, 0.88, 0.95, 0.86, 0.96],
        [0.66, 0.84, 0.67, 1, 0.62],
        [0.88, 0.72, 1, 0.72, 0.84],
        [0.74, 1, 0.80, 0.94, 0.70]
    ]

    var body: some View {
        Group {
            if ativo && !reduzirMovimento {
                TimelineView(.animation(minimumInterval: 1.0 / 60)) { tempo in
                    linha(em: tempo.date.timeIntervalSinceReferenceDate)
                        .stroke(style: StrokeStyle(lineWidth: 0.64, lineCap: .round))
                }
            } else {
                Image(ativo ? "NotchGravando" : "NotchSimbolo")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: 18, height: 6)
        .accessibilityHidden(true)
    }

    private func linha(em tempo: TimeInterval) -> Path {
        let fase = tempo.truncatingRemainder(dividingBy: 1.2) / 0.3
        let quadro = min(Int(fase), Self.quadros.count - 1)
        let seguinte = (quadro + 1) % Self.quadros.count
        let t = CGFloat(fase - Double(quadro))
        let suave = t * t * (3 - 2 * t)
        let amplitudes = zip(Self.quadros[quadro], Self.quadros[seguinte]).map { a, b in
            a + (b - a) * suave
        }
        let pontos = Self.pontos.enumerated().map { indice, ponto in
            let fator = (2...6).contains(indice) ? amplitudes[indice - 2] : 0
            return CGPoint(x: ponto.x, y: 3 + ponto.desvio * fator)
        }
        return Path { caminho in
            caminho.move(to: pontos[0])
            for (a, b) in zip(pontos, pontos.dropFirst()) {
                let alca = (b.x - a.x) * 0.42
                caminho.addCurve(to: b, control1: CGPoint(x: a.x + alca, y: a.y),
                                  control2: CGPoint(x: b.x - alca, y: b.y))
            }
        }
    }
}
#endif
