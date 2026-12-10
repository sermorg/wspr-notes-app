import SwiftUI

struct TelaGravando: View {
    let inicio: Date
    let instrucao: Bool
    let parar: () async -> Void
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        VStack(spacing: 24) {
            Text(instrucao ? "Gravando instrução" : "Gravando").font(.system(.title, design: .serif))
            TimelineView(.periodic(from: inicio, by: 1)) { relogio in
                let segundos = max(0, Int(relogio.date.timeIntervalSince(inicio)))
                Text(String(format: "%02d:%02d", segundos / 60, segundos % 60))
                    .font(.system(.largeTitle, design: .serif).monospacedDigit())
            }
            Sussurro(gravando: true)
                .frame(width: 170, height: 46)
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
