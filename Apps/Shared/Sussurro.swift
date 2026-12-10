import SwiftUI

struct Sussurro: View {
    enum Modo: Equatable { case gravando, enviando }

    let modo: Modo
    let cor: Color
    let reduzirMovimento: Bool
    @State private var inicio = Date.now

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduzirMovimento)) { contexto in
            let tempo = max(0, contexto.date.timeIntervalSince(inicio))
            Canvas { contexto, tamanho in
                let meio = tamanho.height / 2
                let escala = tamanho.width / 730
                let ciclo = tempo.truncatingRemainder(dividingBy: 1.6) / 1.3
                let deslocamento = modo == .enviando && !reduzirMovimento ? ciclo * 780 - 280 : 0
                let pontos: [(CGFloat, CGFloat)] = [
                    (236, 0), (282, -48), (374, 48), (466, -132),
                    (558, 132), (650, -48), (742, 48), (788, 0)
                ]
                let onda = pontos.enumerated().map { indice, ponto in
                    let amplitude = reduzirMovimento ? 0.14 :
                        modo == .enviando ? 0.65 : 0.78 + 0.22 * sin(tempo * 5 + Double(indice / 2))
                    return CGPoint(x: (ponto.0 - 147 + deslocamento) * escala,
                                   y: meio + ponto.1 / 150 * meio * amplitude)
                }
                var linha = Path()
                linha.move(to: CGPoint(x: min(0, onda[0].x), y: meio))
                linha.addLine(to: onda[0])
                linha.move(to: onda[pontos.count - 1])
                linha.addLine(to: CGPoint(x: max(tamanho.width, onda[pontos.count - 1].x), y: meio))
                let espessura = max(1.3, tamanho.width * 0.018)
                contexto.stroke(linha, with: .color(cor), lineWidth: espessura)
                var centro = Path()
                centro.move(to: onda[0])
                for (anterior, atual) in zip(onda, onda.dropFirst()) {
                    let alca = (atual.x - anterior.x) * 0.52
                    centro.addCurve(to: atual,
                                    control1: CGPoint(x: anterior.x + alca, y: anterior.y),
                                    control2: CGPoint(x: atual.x - alca, y: atual.y))
                }
                contexto.stroke(centro, with: .color(modo == .gravando ? Tema.gravando : cor), lineWidth: espessura)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
}
