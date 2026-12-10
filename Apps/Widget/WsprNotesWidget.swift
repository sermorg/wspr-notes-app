import ActivityKit
import SwiftUI
import WidgetKit
import WsprCore

private struct Adesivo: TimelineEntry {
    let date: Date
    let id: UUID?
    let titulo: String?
    let trecho: String?
}

private struct ProvedorAdesivo: TimelineProvider {
    func placeholder(in context: Context) -> Adesivo {
        Adesivo(date: .now, id: nil, titulo: "Revisão do carro", trecho: "Ligar pra oficina na sexta.")
    }

    func getSnapshot(in context: Context, completion: @escaping (Adesivo) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : ler())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Adesivo>) -> Void) {
        completion(Timeline(entries: [ler()], policy: .never))
    }

    private func ler() -> Adesivo {
        let pasta = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.io.polpa.wsprnotes")
        let nota = pasta.flatMap {
            try? ArquivoNotas(url: $0.appending(path: "adesivo.json")).carregar().first
        }
        return Adesivo(date: .now, id: nota?.id, titulo: nota.map { PayloadNota(nota: $0).titulo },
                       trecho: nota.map { String($0.texto.prefix(180)) })
    }
}

private struct CartaoWidget: View {
    let entrada: Adesivo
    @Environment(\.widgetFamily) private var familia
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if familia == .accessoryRectangular {
                Text(entrada.titulo == nil ? "Wspr Notes" : "Última nota")
                    .font(.caption.weight(.semibold))
                Text(entrada.trecho ?? "Nenhuma nota ainda").font(.caption2).lineLimit(2)
            } else {
                Text(entrada.titulo ?? "Nenhuma nota ainda")
                    .font(.system(.title3, design: .serif))
                    .lineLimit(2)
                if let trecho = entrada.trecho {
                    Text(trecho).font(.caption).lineLimit(familia == .systemSmall ? 3 : 4)
                } else {
                    Text("Abrir o app").font(.caption)
                }
            }
        }
        .privacySensitive(entrada.id != nil)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) {
            if familia != .accessoryRectangular {
                esquema == .dark ? Color(white: 0.11) : Color(red: 247/255, green: 246/255, blue: 242/255)
            }
        }
        .widgetURL(entrada.id.flatMap { NotaFixada.link($0) } ?? URL(string: "wsprnotes://inicio"))
    }
}

private struct WsprNotesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WsprNotesWidget", provider: ProvedorAdesivo()) { entrada in
            CartaoWidget(entrada: entrada)
        }
        .configurationDisplayName("Nota adesiva")
        .description("Mostra a última nota salva no Wspr Notes.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

private struct AtividadeNota: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NotaFixada.self) { contexto in
            HStack {
                simbolo
                resumo(contexto.state)
                Spacer()
                Image(systemName: "pin")
            }
            .padding(16)
            .widgetURL(NotaFixada.link(contexto.attributes.id))
        } dynamicIsland: { contexto in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { simbolo }
                DynamicIslandExpandedRegion(.trailing) { Image(systemName: "pin") }
                DynamicIslandExpandedRegion(.bottom) { resumo(contexto.state) }
            } compactLeading: {
                simbolo
            } compactTrailing: {
                Image(systemName: "pin").accessibilityLabel("Nota fixada")
            } minimal: {
                Image(systemName: "pin").accessibilityLabel("Nota fixada")
            }
            .widgetURL(NotaFixada.link(contexto.attributes.id))
        }
    }

    private var simbolo: some View {
        Image("NotchSimbolo")
            .renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: 18, height: 6)
            .accessibilityHidden(true)
    }

    private func resumo(_ estado: NotaFixada.ContentState) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Nota fixada").font(.caption2).foregroundStyle(.secondary)
            Text(estado.titulo).font(.headline).lineLimit(1)
            Text(estado.trecho).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .privacySensitive()
    }
}

@main
struct WidgetsWsprNotes: WidgetBundle {
    var body: some Widget {
        WsprNotesWidget()
        AtividadeNota()
    }
}
