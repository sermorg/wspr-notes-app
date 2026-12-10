import SwiftUI

struct TelaGravando: View {
    let inicio: Date
    let instrucao: Bool
    let parar: () async -> Void
    @Environment(\.colorScheme) private var esquema
    @Environment(\.accessibilityReduceMotion) private var reduzirMovimento

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduzirMovimento)) { contexto in
            let tempo = max(0, contexto.date.timeIntervalSince(inicio))
            VStack(spacing: 24) {
                Text(instrucao ? "Gravando instrução" : "Gravando").font(.system(.title, design: .serif))
                TimelineView(.periodic(from: inicio, by: 1)) { relogio in
                    let segundos = max(0, Int(relogio.date.timeIntervalSince(inicio)))
                    Text(String(format: "%02d:%02d", segundos / 60, segundos % 60))
                        .font(.system(.largeTitle, design: .serif).monospacedDigit())
                }
                Canvas { context, tamanho in
                    let meio = tamanho.height / 2
                    var pontas = Path()
                    pontas.move(to: CGPoint(x: 0, y: meio))
                    pontas.addLine(to: CGPoint(x: tamanho.width * 0.2, y: meio))
                    pontas.move(to: CGPoint(x: tamanho.width * 0.8, y: meio))
                    pontas.addLine(to: CGPoint(x: tamanho.width, y: meio))
                    context.stroke(pontas, with: .color(Tema.tinta(esquema)), lineWidth: 3)
                    var onda = Path()
                    onda.move(to: CGPoint(x: tamanho.width * 0.2, y: meio))
                    for (i, altura) in [14.0, -30, 14].enumerated() {
                        let x = tamanho.width * (0.2 + 0.2 * Double(i))
                        let largura = tamanho.width * 0.2
                        let amplitude = reduzirMovimento ? 0.15 : 0.75 + 0.25 * sin(tempo * (3 + Double(i)) + Double(i))
                        onda.addQuadCurve(
                            to: CGPoint(x: x + largura, y: meio),
                            control: CGPoint(x: x + largura / 2, y: meio + altura * amplitude)
                        )
                    }
                    context.stroke(onda, with: .color(Tema.gravando), lineWidth: 3)
                }
                .frame(width: 170, height: 46)
                .accessibilityHidden(true)
                Button {
                    Task { await parar() }
                } label: {
                    Label("Parar", systemImage: "stop.fill")
                }
                .buttonStyle(BotaoPilula())
            }
            .padding(36)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(Tema.tinta(esquema))
            .background(Tema.papel(esquema).ignoresSafeArea())
        }
    }
}
