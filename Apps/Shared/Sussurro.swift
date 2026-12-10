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
