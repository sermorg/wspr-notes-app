import SwiftUI
import WsprCore

struct Conteudo: View {
    let app: AppModel
    @Environment(\.colorScheme) private var esquema
    @State private var busca = ""
    @State private var ajustes = false

    var body: some View {
        @Bindable var app = app
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(Tema.nome)
                        .font(.system(.largeTitle, design: .serif))
                    EstadoLocal(app: app)
                    let notas = app.notas.filter { $0.corresponde(a: busca) }
                    if notas.isEmpty {
                        Text(busca.isEmpty ? "Nenhuma nota por aqui." : "Nenhuma nota encontrada.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(notas) { nota in
                        Rectangle().fill(Tema.divisoria).frame(height: 1)
                        NavigationLink(value: nota.id) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(nota.texto).lineLimit(2)
                                Spacer()
                                Text(nota.criadaEm, format: .dateTime.day().month().hour().minute())
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: 620, alignment: .leading)
                .padding(24)
                .frame(maxWidth: .infinity)
            }
            .searchable(text: $busca, prompt: "Buscar notas")
            .toolbar {
                Button("Ajustes", systemImage: "gearshape") { ajustes = true }
            }
            .sheet(isPresented: $ajustes) { AjustesEnvio(envio: app.envio, modeloGrande: $app.modeloGrande) }
            .navigationDestination(for: UUID.self) { id in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        EstadoLocal(app: app)
                        DetalheNota(app: app, id: id)
                    }
                    .frame(maxWidth: 620, alignment: .leading)
                    .padding(24)
                    .frame(maxWidth: .infinity)
                }
                .background(Tema.papel(esquema))
            }
            .safeAreaInset(edge: .bottom) {
                BotaoGravar(app: app)
                    .padding(14)
                    .frame(maxWidth: .infinity)
                    .background(Tema.papel(esquema))
            }
            .background(Tema.papel(esquema))
        }
        .tint(Tema.tinta(esquema))
        #if os(iOS)
        .overlay {
            if let inicio = app.inicioGravacao {
                TelaGravando(inicio: inicio, instrucao: app.notaDaInstrucao != nil) {
                    await app.gravarOuParar(instrucaoPara: app.notaDaInstrucao)
                }
            }
        }
        #endif
        .alertaLocal(app)
    }
}

struct BotaoGravar: View {
    let app: AppModel

    var body: some View {
        Button {
            Task { await app.gravarOuParar() }
        } label: {
            if let inicio = app.inicioGravacao, app.notaDaInstrucao == nil {
                HStack {
                    Image(systemName: "stop.fill").foregroundStyle(Tema.gravando)
                    Text("Parar")
                    Text(inicio, style: .timer).monospacedDigit()
                }
            } else {
                Label("Gravar nota", systemImage: Tema.icone)
            }
        }
        .buttonStyle(BotaoPilula())
        .disabled(!app.armazenamentoPronto || app.atividade != nil ||
                  app.temAudioPendente || app.notaDaInstrucao != nil)
    }
}

struct DetalheNota: View {
    let app: AppModel
    let id: UUID
    var tituloInstrucao = "Ex.: resuma, faça uma lista de tarefas…"
    @State private var instrucao = ""

    var body: some View {
        if let nota = app.notas.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 12) {
                Text(nota.criadaEm, format: .dateTime.day().month().year().hour().minute())
                    .font(.caption).foregroundStyle(.secondary)
                Text(nota.texto)
                    .font(.system(.title3, design: .serif))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)

                HStack {
                    ShareLink(item: nota.texto) { Label("Compartilhar", systemImage: "square.and.arrow.up") }
                    if nota.podeDesfazer {
                        Button("Desfazer", systemImage: "arrow.uturn.backward") { app.desfazer(em: id) }
                            .disabled(app.ocupado)
                    }
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)

                #if os(macOS)
                Button("Fixar como nota adesiva", systemImage: "pin") {
                    if nota.estaFixada || app.fixar(true, em: id) { app.mostrarAdesivo?(id) }
                }
                #else
                Button(nota.estaFixada ? "Desafixar da tela inicial" : "Fixar na tela inicial",
                       systemImage: nota.estaFixada ? "pin.slash" : "pin") {
                    app.fixar(!nota.estaFixada, em: id)
                }
                if nota.estaFixada {
                    Text("Adicione o widget Nota adesiva à Tela de Início.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                #endif

                if let erro = app.envio.erros[id.uuidString] {
                    Text("Falha no envio. \(erro)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button("Reenviar", systemImage: "arrow.clockwise") {
                        Task { await app.envio.enviar(nota) }
                    }
                    .disabled(!app.envio.ativo || app.envio.emEnvio.contains(id))
                }

                if nota.versoes.count > 1 {
                    DisclosureGroup("Versões") {
                        ForEach(Array(nota.versoes.enumerated()), id: \.offset) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.element.instrucao ?? "Transcrição original")
                                    .font(.caption.weight(.semibold))
                                Text(item.element.texto).textSelection(.enabled)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 6)
                        }
                    }
                }

                if app.podeIterar || app.notaDaInstrucao == id {
                    editor
                } else {
                    Text("Editar a nota precisa de Apple Intelligence.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button("Resumir") { Task { await app.editar(Nota.pedidoResumo, em: id) } }
                .disabled(app.ocupado)
            TextField(tituloInstrucao, text: $instrucao, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...4)
                .disabled(app.ocupado)
            HStack {
                Button("Aplicar") {
                    Task { await app.editar(instrucao, em: id) }
                }
                .buttonStyle(BotaoPilula())
                .disabled(app.ocupado || instrucao.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                let gravando = app.inicioGravacao != nil && app.notaDaInstrucao == id
                Button(gravando ? "Parar instrução" : "Instrução por voz",
                       systemImage: gravando ? "stop.fill" : "mic") {
                    Task { await app.gravarOuParar(instrucaoPara: id) }
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(gravando ? Tema.gravando : .primary)
                .disabled(!gravando && (app.ocupado || app.temAudioPendente))
            }
        }
    }
}

struct EstadoLocal: View {
    let app: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            switch app.whisper.estado {
            case .inicial, .pronto:
                EmptyView()
            case .baixando(let progresso):
                ProgressView(value: progresso) { Text("Baixando o modelo de transcrição…") }
            case .preparando:
                ProgressView("Preparando o modelo de transcrição…")
            case .falhou:
                Text("O Whisper está indisponível. A transcrição usa o reconhecimento local da Apple.")
                Button("Tentar baixar o modelo") { app.tentarBaixarModelo() }
            }
            if let atividade = app.atividade {
                ProgressView(atividade)
            } else if app.temAudioPendente {
                Text("A gravação está pronta para uma nova tentativa.")
                HStack {
                    Button("Tentar de novo") { Task { await app.transcreverPendente() } }
                    Button("Descartar áudio") { app.descartarAudioPendente() }
                }
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

extension View {
    func alertaLocal(_ app: AppModel) -> some View {
        alert(Text(Tema.nome), isPresented: Binding(
            get: { app.mensagem != nil },
            set: { if !$0 { app.mensagem = nil } }
        )) {
            Button("OK") { app.mensagem = nil }
        } message: {
            Text(app.mensagem ?? "")
        }
    }
}
