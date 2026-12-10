import SwiftUI
import UniformTypeIdentifiers
import WsprCore
#if os(macOS)
import AppKit
#endif

struct AjustesEnvio: View {
    @Bindable var envio: EnvioNotas
    @Binding var modeloGrande: Bool
    @AppStorage("modeloGrandeConsentimento") private var consentiu = false
    @State private var confirmarIA = false
    @State private var confirmarEnvio = false
    @State private var selecionarComando = false
    @Environment(\.dismiss) private var fechar
    @State private var selecionarPasta = false
    @State private var chave = ""
    @State private var chaveAlterada = false
    @State private var testando = false
    @State private var retorno: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("IA") {
                    Toggle("Modelo grande", isOn: Binding(
                        get: { modeloGrande },
                        set: { ativo in
                            if ativo && !consentiu { confirmarIA = true }
                            else { modeloGrande = ativo }
                        }
                    ))
                }

                Section {
                    Toggle("Enviar automaticamente", isOn: Binding(
                        get: { envio.ativo },
                        set: { ativo in
                            if ativo { confirmarEnvio = true }
                            else { envio.ativo = false }
                        }
                    ))
                    .disabled(!envio.configurado)
                    Text("Envia uma cópia da nota assim que ela for salva.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Picker("Destino", selection: $envio.destino) {
                        ForEach(EnvioNotas.Destino.allCases) { destino in
                            Text(destino.nome).tag(destino)
                        }
                    }
                    switch envio.destino {
                    case .pasta:
                        Button(envio.nomePasta.isEmpty ? "Escolher pasta…" : envio.nomePasta) {
                            selecionarPasta = true
                        }
                    case .claude, .codex, .grok, .outro:
                        #if os(macOS)
                        if envio.destino == .outro {
                            Toggle("Usar Atalhos", isOn: $envio.usarAtalho)
                        }
                        if envio.usaComando {
                            LabeledContent("Comando local") {
                                Button(envio.comandos[envio.destino.rawValue].map {
                                    URL(fileURLWithPath: $0).lastPathComponent
                                } ?? "Escolher comando…") { selecionarComando = true }
                            }
                            Text("O comando recebe o caminho do arquivo Markdown como argumento.")
                                .font(.footnote).foregroundStyle(.secondary)
                        } else {
                            campoAtalho
                        }
                        #else
                        campoAtalho
                        #endif
                    case .atalhos:
                        TextField("Nome do atalho", text: $envio.nomeAtalho)
                        Text("Passe a Entrada do Atalho para a ação Nota pronta para obter o texto.")
                            .font(.footnote).foregroundStyle(.secondary)
                    case .webhook:
                        TextField("URL HTTPS", text: $envio.urlWebhook)
                        SecureField("Chave opcional", text: Binding(
                            get: { chave },
                            set: { chave = $0; chaveAlterada = true }
                        ))
                        Button("Salvar chave") {
                            do {
                                try salvarChave()
                                retorno = "Chave atualizada."
                            } catch { retorno = error.localizedDescription }
                        }
                        .disabled(!chaveAlterada)
                    }
                } header: {
                    Text("Envio automático").tituloWspr(.title2)
                }

                Section {
                    Button("Testar envio") {
                        testando = true
                        retorno = nil
                        Task {
                            defer { testando = false }
                            do {
                                if envio.destino == .webhook { try salvarChave() }
                                try await envio.testar()
                                retorno = "Teste enviado."
                            } catch { retorno = error.localizedDescription }
                        }
                    }
                    .disabled(testando || !envio.configurado)
                    if testando { ProgressView("Testando envio…") }
                    if let retorno { Text(retorno).font(.callout) }
                }
            }
            .confirmationDialog("Autorizar envio automático", isPresented: $confirmarEnvio, titleVisibility: .visible) {
                Button("Autorizar e ativar") {
                    do {
                        if envio.destino == .webhook { try salvarChave() }
                        envio.ativo = envio.configurado
                    } catch { retorno = error.localizedDescription }
                }
            } message: {
                Text("As novas notas serão copiadas para \(envio.destino.nome). Confirme que esse destino tem sua autorização.")
            }
            .alert("Modelo grande", isPresented: $confirmarIA) {
                Button("Continuar") { consentiu = true; modeloGrande = true }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("O texto da nota vai pro provedor do modelo pra gerar a resposta.")
            }
            .formStyle(.grouped)
            .navigationTitle("Ajustes")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Concluir") {
                        do {
                            try salvarChave()
                            fechar()
                        } catch { retorno = error.localizedDescription }
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 370)
        .onChange(of: selecionarComando) { _, selecionar in
            guard selecionar else { return }
            selecionarComando = false
            let painel = NSOpenPanel()
            painel.canChooseDirectories = false
            painel.canChooseFiles = true
            if painel.runModal() == .OK, let url = painel.url { envio.escolherComando(url) }
        }
        #endif
        .fileImporter(isPresented: $selecionarPasta, allowedContentTypes: [.folder]) { resultado in
            do {
                try envio.escolherPasta(resultado.get())
                retorno = nil
            } catch { retorno = error.localizedDescription }
        }
        .onAppear {
            do { chave = try envio.lerChave() }
            catch { retorno = error.localizedDescription }
        }
    }

    private var campoAtalho: some View {
        TextField("Nome do atalho", text: $envio.atalhoSelecionado)
    }

    private func salvarChave() throws {
        guard chaveAlterada else { return }
        try envio.salvarChave(chave)
        chaveAlterada = false
    }
}

struct EstadoEnvioNota: View {
    let app: AppModel
    let nota: Nota
    @State private var ajustes = false
    @State private var confirmarTentativa = false

    var body: some View {
        @Bindable var app = app
        let id = nota.id.uuidString
        Group {
            if app.envio.emEnvio.contains(nota.id) {
                ProgressView("Enviando…").controlSize(.small)
            } else if app.envio.erros[id] != nil {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Agente não respondeu, a nota ficou salva aqui")
                    HStack {
                        Button("Ajustes") { ajustes = true }
                        Button("Tentar de novo") { confirmarTentativa = true }
                            .disabled(!app.envio.configurado)
                    }
                }
            } else if let confirmacao = app.envio.confirmacoes[id] {
                Label(confirmacao, systemImage: "checkmark")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .confirmationDialog("Enviar para \(app.envio.destino.nome)?", isPresented: $confirmarTentativa) {
            Button("Enviar") { Task { await app.envio.enviar(nota, manual: true) } }
        }
        .sheet(isPresented: $ajustes) {
            AjustesEnvio(envio: app.envio, modeloGrande: $app.modeloGrande)
        }
    }
}
