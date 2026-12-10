import SwiftUI
import WidgetKit
import WsprCore

private struct Adesivo: TimelineEntry {
    let date: Date
    let texto: String?
}

private struct ProvedorAdesivo: TimelineProvider {
    func placeholder(in context: Context) -> Adesivo {
        Adesivo(date: .now, texto: "Ideias para a próxima reunião")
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
            try? ArquivoNotas(url: $0.appending(path: "adesivo.json")).carregar().first(where: \.estaFixada)
        }
        return Adesivo(date: .now, texto: nota?.texto)
    }
}

@main
struct WsprNotesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WsprNotesWidget", provider: ProvedorAdesivo()) { entrada in
            Text(entrada.texto ?? "Fixe uma nota no Wspr Notes.")
                .font(.system(.body, design: .serif))
                .foregroundStyle(Color.black)
                .privacySensitive(entrada.texto != nil)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .containerBackground(for: .widget) {
                    Color(red: 1, green: 0.96, blue: 0.83)
                }
        }
        .configurationDisplayName("Nota adesiva")
        .description("Mostra a nota fixada no Wspr Notes.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
