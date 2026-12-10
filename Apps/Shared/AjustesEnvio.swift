import SwiftUI
import UniformTypeIdentifiers

struct AjustesEnvio: View {
    @Bindable var envio: EnvioNotas
    @Binding var modeloGrande: Bool
    @AppStorage("modeloGrandeConsentimento") private var consentiu = false
    @State private var confirmarIA = false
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

                Section("Enviar notas") {
                    Toggle("Enviar automaticamente", isOn: $envio.ativo)
                    Picker("Destino", selection: $envio.destino) {
                        ForEach(EnvioNotas.Destino.allCases) { destino in
                            Text(destino.rawValue).tag(destino)
                        }
                    }
                    switch envio.destino {
                    case .pasta:
                        Button(envio.nomePasta.isEmpty ? "Escolher pasta…" : "Pasta: \(envio.nomePasta)") {
                            selecionarPasta = true
                        }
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
                    .disabled(testando)
                    if testando { ProgressView("Testando envio…") }
                    if let retorno { Text(retorno).font(.callout) }
                }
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

    private func salvarChave() throws {
        guard chaveAlterada else { return }
        try envio.salvarChave(chave)
        chaveAlterada = false
    }
}
