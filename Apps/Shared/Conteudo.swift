import SwiftUI
import UniformTypeIdentifiers
import WsprCore

struct Conteudo: View {
    @Bindable var app: AppModel
    @State private var importar = false
    @Environment(\.colorScheme) private var tema

    private var grafite: Color { Color(white: 18.0 / 255) }
    private var fundo: Color { tema == .dark ? grafite : .white }
    private var texto: Color { tema == .dark ? .white : grafite }
    private var textoSecundario: Color { tema == .dark ? Color(white: 163.0 / 255) : grafite.opacity(0.7) }

    var body: some View {
        TabView {
            Tab("Início", systemImage: "waveform") {
                NavigationStack { inicio }
            }
            Tab("Histórico", systemImage: "clock") {
                NavigationStack {
                    List(app.recados) { recado in link(recado) }
                        .overlay {
                            if app.recados.isEmpty {
                                ContentUnavailableView("Nenhum recado", systemImage: "waveform")
                            }
                        }
                        .navigationTitle("Histórico")
                        .navigationDestination(for: UUID.self, destination: detalhe)
                }
            }
            Tab("Ajustes", systemImage: "gearshape") {
                NavigationStack { Ajustes(app: app).navigationTitle("Ajustes") }
            }
        }
        .tint(.primary)
        .disabled(app.inicioGravacao != nil)
        .accessibilityHidden(app.inicioGravacao != nil)
        .overlay {
            if let inicio = app.inicioGravacao {
                TelaGravando(inicio: inicio) { await app.parar() }
            }
        }
        .fileImporter(isPresented: $importar, allowedContentTypes: [.audio]) { resultado in
            Task {
                do { try await app.importar(resultado.get()) }
                catch { app.mensagem = error.localizedDescription }
            }
        }
        .alert("Wspr Sync", isPresented: Binding(
            get: { app.mensagem != nil },
            set: { if !$0 { app.mensagem = nil } }
        )) {
            Button("OK") { app.mensagem = nil }
        } message: {
            Text(app.mensagem ?? "")
        }
    }

    private var inicio: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Vai pro \(app.servico.rawValue)")
                    .font(.title2.weight(.semibold))
                ForEach(Array(app.recados.prefix(3))) { recado in
                    Divider()
                    link(recado)
                }
            }
            .padding(24)
            .frame(maxWidth: 560, alignment: .leading)
        }
        .navigationTitle("Wspr Sync")
        .navigationDestination(for: UUID.self, destination: detalhe)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                Button {
                    Task { await app.gravar() }
                } label: {
                    Label("Tocar pra gravar", systemImage: "mic.fill")
                        .padding(.vertical, 14)
                        .padding(.horizontal, 22)
                        .foregroundStyle(fundo)
                        .background(texto, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(app.iniciandoGravacao)
                Button("ou subir um áudio") { importar = true }
                    .buttonStyle(.plain)
            }
            .padding(.vertical, 22)
            .frame(maxWidth: .infinity)
            .background(fundo)
        }
        .background(fundo.ignoresSafeArea())
    }

    private func link(_ recado: Recado) -> some View {
        NavigationLink(value: recado.id) {
            VStack(alignment: .leading, spacing: 4) {
                Text(recado.primeiraFrase)
                    .font(.headline)
                    .lineLimit(1)
                Text(recado.criadoEm, format: .dateTime.day().month().hour().minute())
                    .font(.caption)
                    .foregroundStyle(textoSecundario)
                Label(recado.textoStatus, systemImage: recado.iconeStatus)
                    .font(.subheadline)
                if let resultado = recado.resultado, !resultado.isEmpty {
                    Text(resultado).lineLimit(1).foregroundStyle(textoSecundario)
                }
            }
            .padding(.vertical, 3)
        }
    }

    @ViewBuilder
    private func detalhe(_ id: UUID) -> some View {
        if let recado = app.recados.first(where: { $0.id == id }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label(recado.textoStatus, systemImage: recado.iconeStatus)
                    Text(recado.criadoEm, format: .dateTime.day().month().hour().minute())
                        .foregroundStyle(.secondary)
                    if let transcricao = recado.transcricao {
                        Text(transcricao).textSelection(.enabled)
                    }
                    if let resultado = recado.resultado, !resultado.isEmpty {
                        Divider()
                        Text(.init(resultado)).textSelection(.enabled)
                    }
                    if let erro = recado.detalheErro { Text(erro).foregroundStyle(.secondary) }
                    if recado.status == .erro {
                        Button("Tentar de novo") { Task { await app.tentarDeNovo(recado) } }
                            .buttonStyle(.bordered)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .navigationTitle("Recado")
        }
    }
}

private struct Ajustes: View {
    @Bindable var app: AppModel
    @State private var chave = ""
    @State private var chaveSalva = false

    var body: some View {
        Form {
            Section("Envio") {
                Picker("Destino", selection: $app.servico) {
                    ForEach(AppModel.Servico.allCases) { Text($0.rawValue).tag($0) }
                }
                switch app.servico {
                case .grok:
                    TextField("URL da rotina", text: $app.urlGrok)
                        .entradaTecnica()
                case .webhook:
                    TextField("URL do webhook", text: $app.urlWebhook)
                        .entradaTecnica()
                case .claude, .openAI:
                    TextField("Modelo", text: app.servico == .claude ? $app.modeloClaude : $app.modeloOpenAI)
                        .entradaTecnica()
                    SecureField(chaveSalva ? "Substituir chave da API" : "Chave da API", text: $chave)
                        .entradaTecnica()
                    Button("Salvar chave") { salvarChave(chave) }
                        .disabled(chave.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if chaveSalva {
                        Button("Apagar chave", role: .destructive) { salvarChave("") }
                    }
                }
            }
            Section("Transcrição") {
                TextField("Idioma (ex. pt-BR)", text: $app.idioma)
                    .entradaTecnica()
                Toggle("Apagar áudio depois de transcrito", isOn: $app.apagarAudio)
            }
            Section("Instrução fixa") {
                TextField("Instrução fixa", text: $app.instrucao, axis: .vertical)
                    .lineLimit(3...6)
            }
        }
        .formStyle(.grouped)
        .onChange(of: app.servico, initial: true) { _, servico in
            chave = ""
            chaveSalva = (servico == .claude || servico == .openAI) &&
                ((try? Keychain.ler(servico.rawValue)) != nil)
        }
    }

    private func salvarChave(_ valor: String) {
        do {
            let limpa = valor.trimmingCharacters(in: .whitespacesAndNewlines)
            try Keychain.salvar(limpa, conta: app.servico.rawValue)
            chave = ""
            chaveSalva = !limpa.isEmpty
        } catch {
            app.mensagem = error.localizedDescription
        }
    }
}

private extension View {
    @ViewBuilder
    func entradaTecnica() -> some View {
        #if os(iOS)
        textInputAutocapitalization(.never).autocorrectionDisabled()
        #else
        autocorrectionDisabled()
        #endif
    }
}

private extension Recado {
    var primeiraFrase: String {
        guard let transcricao, !transcricao.isEmpty else { return "Recado de voz" }
        guard let fim = transcricao.firstIndex(where: { ".!?\n".contains($0) }) else { return transcricao }
        return String(transcricao[...fim])
    }

    var textoStatus: String {
        switch status {
        case .gravado: "Gravado"
        case .transcrevendo: "Transcrevendo"
        case .enviando: "Subindo"
        case .enviado: resultado?.isEmpty == false ? "Feito" : "Com o agente"
        case .erro: "Não deu certo"
        case .semInternet: "Vou mandar quando voltar a internet"
        }
    }

    var iconeStatus: String {
        switch status {
        case .gravado: "mic"
        case .transcrevendo: "waveform"
        case .enviando: "arrow.up.circle"
        case .enviado: "checkmark.circle"
        case .erro: "exclamationmark.circle"
        case .semInternet: "wifi.slash"
        }
    }
}
