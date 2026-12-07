import AVFoundation
import Foundation
import Network
import Observation
import WsprCore

@MainActor
@Observable
final class AppModel {
    enum Servico: String, CaseIterable, Identifiable {
        case grok = "Grok Bot"
        case claude = "Claude"
        case openAI = "OpenAI"
        case webhook = "Webhook"

        var id: String { rawValue }

        init(_ destino: Destino) {
            switch destino {
            case .grokBot: self = .grok
            case .claude: self = .claude
            case .openAI: self = .openAI
            case .webhook: self = .webhook
            }
        }

        var modeloPadrao: String {
            self == .claude ? Destino.modeloClaude : Destino.modeloOpenAI
        }
    }

    @ObservationIgnored private let preferencias = UserDefaults.standard
    @ObservationIgnored private let gravador = Gravador()
    @ObservationIgnored private let transcritor: any Transcritor = TranscritorApple()
    @ObservationIgnored private let monitor = NWPathMonitor()
    @ObservationIgnored private var fila: Fila?
    @ObservationIgnored private var processando = false
    @ObservationIgnored private var processarNovamente = false
    @ObservationIgnored private var reenvio: Task<Void, Never>?

    private(set) var recados: [Recado] = []
    private(set) var inicioGravacao: Date?
    private(set) var iniciandoGravacao = false
    private(set) var online: Bool?
    var mensagem: String?

    var servico: Servico {
        didSet { preferencias.set(servico.rawValue, forKey: "servico") }
    }
    var urlGrok: String {
        didSet { preferencias.set(urlGrok, forKey: "urlGrok") }
    }
    var urlWebhook: String {
        didSet { preferencias.set(urlWebhook, forKey: "urlWebhook") }
    }
    var modeloClaude: String {
        didSet { preferencias.set(modeloClaude, forKey: "modeloClaude") }
    }
    var modeloOpenAI: String {
        didSet { preferencias.set(modeloOpenAI, forKey: "modeloOpenAI") }
    }
    var idioma: String {
        didSet { preferencias.set(idioma, forKey: "idioma") }
    }
    var instrucao: String {
        didSet { preferencias.set(instrucao, forKey: "instrucao") }
    }
    var apagarAudio: Bool {
        didSet { preferencias.set(apagarAudio, forKey: "apagarAudio") }
    }

    init() {
        let defaults = UserDefaults.standard
        servico = defaults.string(forKey: "servico").flatMap(Servico.init(rawValue:)) ?? .grok
        urlGrok = defaults.string(forKey: "urlGrok") ?? ""
        urlWebhook = defaults.string(forKey: "urlWebhook") ?? ""
        modeloClaude = defaults.string(forKey: "modeloClaude") ?? Destino.modeloClaude
        modeloOpenAI = defaults.string(forKey: "modeloOpenAI") ?? Destino.modeloOpenAI
        idioma = defaults.string(forKey: "idioma") ?? "pt-BR"
        instrucao = defaults.string(forKey: "instrucao") ?? Recado.instrucaoPadrao
        apagarAudio = defaults.object(forKey: "apagarAudio") as? Bool ?? true
    }

    func ativar() {
        if fila == nil {
            do {
                fila = try Fila(pasta: Fila.pastaPadrao())
            } catch {
                mensagem = error.localizedDescription
                return
            }
            monitor.pathUpdateHandler = { @Sendable [weak self] caminho in
                let disponivel = caminho.status == .satisfied
                Task { @MainActor in
                    self?.online = disponivel
                    self?.processar()
                }
            }
            monitor.start(queue: DispatchQueue(label: "com.sermorg.wsprsync.rede"))
        }
        processar()
    }

    private func destino(_ servico: Servico) -> Destino {
        func limpo(_ texto: String) -> String { texto.trimmingCharacters(in: .whitespacesAndNewlines) }
        switch servico {
        case .grok: return .grokBot(urlDaRotina: URL(string: limpo(urlGrok)))
        case .webhook: return .webhook(url: URL(string: limpo(urlWebhook)))
        case .claude:
            let modelo = limpo(modeloClaude)
            return .claude(modelo: modelo.isEmpty ? servico.modeloPadrao : modelo)
        case .openAI:
            let modelo = limpo(modeloOpenAI)
            return .openAI(modelo: modelo.isEmpty ? servico.modeloPadrao : modelo)
        }
    }

    func gravar() async {
        guard let fila, inicioGravacao == nil, !iniciandoGravacao else { return }
        iniciandoGravacao = true
        defer { iniciandoGravacao = false }
        let arquivo = fila.pasta.appendingPathComponent("\(UUID().uuidString).m4a")
        do {
            try await gravador.iniciar(em: arquivo)
            inicioGravacao = .now
        } catch {
            try? FileManager.default.removeItem(at: arquivo)
            mensagem = error.localizedDescription
        }
    }

    func parar() async {
        guard let inicioGravacao else { return }
        self.inicioGravacao = nil
        do {
            let (arquivo, duracao) = try gravador.parar()
            guard let id = UUID(uuidString: arquivo.deletingPathExtension().lastPathComponent) else { return }
            try await enfileirar(arquivo, id: id, data: inicioGravacao, duracao: duracao)
        } catch {
            mensagem = error.localizedDescription
        }
    }

    func importar(_ origem: URL) async {
        guard let fila else { return }
        let acesso = origem.startAccessingSecurityScopedResource()
        defer { if acesso { origem.stopAccessingSecurityScopedResource() } }
        let id = UUID()
        let arquivo = fila.pasta.appendingPathComponent(id.uuidString)
            .appendingPathExtension(origem.pathExtension)
        do {
            try FileManager.default.copyItem(at: origem, to: arquivo)
            try await enfileirar(arquivo, id: id, data: .now)
        } catch {
            try? FileManager.default.removeItem(at: arquivo)
            mensagem = error.localizedDescription
        }
    }

    func enfileirar(_ arquivo: URL, id: UUID, data: Date, duracao: TimeInterval? = nil) async throws {
        guard let fila else { throw CocoaError(.fileWriteUnknown) }
        if await fila.recados().contains(where: { $0.id == id }) { return }
        let segundos: TimeInterval
        if let duracao {
            segundos = duracao
        } else {
            segundos = try await AVURLAsset(url: arquivo).load(.duration).seconds
        }
        guard segundos.isFinite, segundos > 0 else { throw Gravador.Erro.semAudio }
        let recado = Recado(
            id: id, criadoEm: data, duracao: segundos, arquivoAudio: arquivo.lastPathComponent,
            destino: destino(servico), idioma: idiomaAjustado, instrucao: instrucao, apagarAudio: apagarAudio
        )
        try await fila.inserir(recado)
        recados = await fila.recados()
        processar()
    }

    func jaEnfileirado(_ id: UUID) async -> Bool {
        await fila?.recados().contains(where: { $0.id == id }) ?? false
    }

    private var idiomaAjustado: String {
        let texto = idioma.trimmingCharacters(in: .whitespacesAndNewlines)
        return texto.isEmpty ? "pt-BR" : texto
    }

    func tentarDeNovo(_ recado: Recado) async {
        guard let fila else { return }
        do {
            // Corrige configuração inválida sem trocar de serviço nem perder a transcrição.
            let corrigido: Destino?
            if recado.detalheErro == Requisicoes.Erro.urlInvalida.localizedDescription ||
                recado.detalheErro == Requisicoes.Erro.faltaChave.localizedDescription ||
                recado.detalheErro == Requisicoes.Erro.http(400).localizedDescription ||
                recado.detalheErro == Requisicoes.Erro.http(404).localizedDescription {
                corrigido = destino(Servico(recado.destino))
            } else {
                corrigido = nil
            }
            try await fila.atualizar(
                recado.id, para: .gravado, destino: corrigido,
                idioma: recado.transcricao == nil ? idiomaAjustado : nil
            )
            processar()
        } catch {
            mensagem = error.localizedDescription
        }
    }

    private func processar() {
        guard let fila else { return }
        if processando {
            processarNovamente = true
            return
        }
        processando = true
        Task {
            repeat {
                processarNovamente = false
                recados = await fila.recados()
                for recado in recados.reversed() where recado.status != .enviado && recado.status != .erro {
                    do {
                        try await processar(recado, na: fila)
                    } catch {
                        mensagem = error.localizedDescription
                    }
                }
                recados = await fila.recados()
            } while processarNovamente
            processando = false
        }
    }

    private func atualizar(
        _ id: UUID, na fila: Fila, para status: Recado.Status,
        transcricao: String? = nil, resultado: String? = nil, erro: String? = nil
    ) async throws -> Recado {
        let recado = try await fila.atualizar(
            id, para: status, transcricao: transcricao, resultado: resultado, erro: erro
        )
        recados = await fila.recados()
        return recado
    }

    private func processar(_ original: Recado, na fila: Fila) async throws {
        var recado = original
        let id = recado.id
        let audio = fila.pasta.appendingPathComponent(recado.arquivoAudio)
        if recado.transcricao == nil {
            _ = try await atualizar(id, na: fila, para: .transcrevendo)
            let texto: String
            do {
                texto = try await transcritor.transcrever(audio, idioma: recado.idioma)
            } catch {
                _ = try await atualizar(id, na: fila, para: .erro, erro: error.localizedDescription)
                return
            }
            recado = try await atualizar(id, na: fila, para: .enviando, transcricao: texto)
        }
        if recado.apagarAudio {
            do {
                try FileManager.default.removeItem(at: audio)
            } catch let erro as CocoaError where erro.code == .fileNoSuchFile || erro.code == .fileReadNoSuchFile {
                // O áudio já foi apagado em uma tentativa anterior.
            } catch {
                mensagem = "Não foi possível apagar a cópia do áudio."
            }
        }
        if recado.status == .semInternet, online != true { return }
        if recado.status != .enviando {
            recado = try await atualizar(id, na: fila, para: .enviando)
        }
        if online == false {
            _ = try await atualizar(id, na: fila, para: .semInternet)
            return
        }
        let resultado: String?
        do {
            let destino = Servico(recado.destino)
            let chave = destino == .claude || destino == .openAI ? try Keychain.ler(destino.rawValue) : nil
            let pedido = try Requisicoes.montar(recado, apiKey: chave)
            let (dados, resposta) = try await URLSession.shared.data(for: pedido)
            resultado = try Requisicoes.resultado(dados, resposta: resposta, destino: recado.destino)
        } catch let erro as URLError where online == false ||
            erro.code == .notConnectedToInternet || erro.code == .networkConnectionLost {
            _ = try await atualizar(id, na: fila, para: .semInternet)
            if online == true, reenvio == nil {
                reenvio = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(30))
                    self?.reenvio = nil
                    self?.processar()
                }
            }
            return
        } catch {
            _ = try await atualizar(id, na: fila, para: .erro, erro: error.localizedDescription)
            return
        }
        _ = try await atualizar(id, na: fila, para: .enviado, resultado: resultado)
    }
}
