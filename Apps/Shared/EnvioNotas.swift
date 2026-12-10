import AppIntents
import CryptoKit
import Foundation
import Observation
import WsprCore
#if os(macOS)
import AppKit
#else
import UIKit
#endif

@MainActor
@Observable
final class EnvioNotas {
    enum Destino: String, CaseIterable, Identifiable {
        case pasta = "Pasta Markdown"
        case claude = "Claude Code"
        case codex = "Codex"
        case grok = "Grok Bot"
        case outro = "Outro agente"
        case atalhos = "Atalhos"
        case webhook = "Webhook"

        var id: Self { self }
        var agente: Bool { self == .claude || self == .codex || self == .grok || self == .outro }
        var nome: String { self == .pasta ? "Pasta" : rawValue }
        var confirmacao: String { self == .pasta ? "Enviada pra pasta" : "Enviada pro \(nome)" }
    }

    private static let contaChave = "wspr-notes-webhook"
    private let preferencias = UserDefaults.standard
    private var callbacks: [UUID: CheckedContinuation<Void, any Error>] = [:]
    private(set) var emEnvio: Set<UUID> = []
    private(set) var erros: [String: String] = UserDefaults.standard
        .dictionary(forKey: "envio.erros") as? [String: String] ?? [:]

    private(set) var confirmacoes: [String: String] = UserDefaults.standard
        .dictionary(forKey: "envio.confirmacoes") as? [String: String] ?? [:]
    private var entregas: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "envio.entregas") ?? [])

    var ativo = UserDefaults.standard.bool(forKey: "envio.ativo") {
        didSet { preferencias.set(ativo, forKey: "envio.ativo") }
    }
    var destino = Destino(rawValue: UserDefaults.standard.string(forKey: "envio.destino") ?? "") ?? .pasta {
        didSet {
            preferencias.set(destino.rawValue, forKey: "envio.destino")
            if oldValue != destino { ativo = false }
        }
    }
    private(set) var nomePasta = UserDefaults.standard.string(forKey: "envio.nomePasta") ?? ""
    var nomeAtalho = UserDefaults.standard.string(forKey: "envio.atalho") ?? "" {
        didSet {
            preferencias.set(nomeAtalho, forKey: "envio.atalho")
            if oldValue != nomeAtalho { ativo = false }
        }
    }
    private var atalhosDeAgentes = UserDefaults.standard.dictionary(forKey: "envio.atalhosDeAgentes") as? [String: String] ?? [:]
    var atalhoSelecionado: String {
        get { destino.agente ? atalhosDeAgentes[destino.rawValue, default: ""] : nomeAtalho }
        set {
            if destino.agente {
                guard newValue != atalhosDeAgentes[destino.rawValue, default: ""] else { return }
                atalhosDeAgentes[destino.rawValue] = newValue
                preferencias.set(atalhosDeAgentes, forKey: "envio.atalhosDeAgentes")
                ativo = false
            } else {
                nomeAtalho = newValue
            }
        }
    }

    var urlWebhook = UserDefaults.standard.string(forKey: "envio.webhook") ?? "" {
        didSet {
            preferencias.set(urlWebhook, forKey: "envio.webhook")
            if oldValue != urlWebhook { ativo = false }
        }
    }

    #if os(macOS)
    var usarAtalho = UserDefaults.standard.bool(forKey: "envio.outroAtalho") {
        didSet {
            preferencias.set(usarAtalho, forKey: "envio.outroAtalho")
            if oldValue != usarAtalho { ativo = false }
        }
    }
    private(set) var comandos = UserDefaults.standard.dictionary(forKey: "envio.comandos") as? [String: String] ?? [:]

    func escolherComando(_ url: URL) {
        comandos[destino.rawValue] = url.path
        preferencias.set(comandos, forKey: "envio.comandos")
        ativo = false
    }
    #endif

    var usaComando: Bool {
        #if os(macOS)
        destino.agente && !(destino == .outro && usarAtalho)
        #else
        false
        #endif
    }

    private var configuracao: String {
        switch destino {
        case .pasta: preferencias.string(forKey: "envio.pastaCaminho") ?? nomePasta
        case .webhook: urlWebhook
        default:
            #if os(macOS)
            usaComando ? comandos[destino.rawValue, default: ""] : atalhoSelecionado
            #else
            atalhoSelecionado
            #endif
        }
    }

    var configurado: Bool {
        if destino == .pasta { return preferencias.data(forKey: "envio.pasta") != nil }
        return !configuracao.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func lerChave() throws -> String { try Keychain.ler(Self.contaChave) ?? "" }

    func salvarChave(_ chave: String) throws {
        try Keychain.salvar(chave.trimmingCharacters(in: .whitespacesAndNewlines), conta: Self.contaChave)
    }

    func escolherPasta(_ url: URL, renovar: Bool = false) throws {
        let acessou = url.startAccessingSecurityScopedResource()
        defer { if acessou { url.stopAccessingSecurityScopedResource() } }
        #if os(macOS)
        let dados = try url.bookmarkData(options: .withSecurityScope)
        #else
        guard acessou else { throw Falha("O app perdeu acesso à pasta.") }
        let dados = try url.bookmarkData(options: .minimalBookmark)
        #endif
        if !renovar { ativo = false }
        preferencias.set(url.path, forKey: "envio.pastaCaminho")
        preferencias.set(dados, forKey: "envio.pasta")
        nomePasta = url.lastPathComponent
        preferencias.set(nomePasta, forKey: "envio.nomePasta")
    }

    func enviar(_ nota: Nota, manual: Bool = false) async {
        guard (ativo || manual), configurado, emEnvio.insert(nota.id).inserted else { return }
        defer { emEnvio.remove(nota.id) }
        let destino = self.destino
        let id = nota.id.uuidString
        let deduplicacao = SHA256.hash(data: Data("\(id)|\(destino.rawValue)|\(configuracao)".utf8))
            .map { String(format: "%02x", $0) }.joined()
        do {
            if !entregas.contains(deduplicacao) {
                try await entregar(nota)
                entregas.insert(deduplicacao)
                preferencias.set(Array(entregas), forKey: "envio.entregas")
            }
            confirmacoes[id] = destino.confirmacao
            erros[id] = nil
        } catch {
            erros[id] = error.localizedDescription
            confirmacoes[id] = nil
        }
        preferencias.set(erros, forKey: "envio.erros")
        preferencias.set(confirmacoes, forKey: "envio.confirmacoes")
    }

    func testar() async throws {
        try await entregar(Nota(transcricao: "Mensagem de teste do Wspr Notes."))
    }

    private func entregar(_ nota: Nota) async throws {
        let payload = PayloadNota(nota: nota)
        switch destino {
        case .pasta:
            try escrever(payload.markdown, id: nota.id)
        case .atalhos:
            try await executarAtalho(String(decoding: try payload.json(), as: UTF8.self))
        case .claude, .codex, .grok, .outro:
            #if os(macOS)
            if usaComando {
                try await executarComando(payload.markdown, id: nota.id)
                return
            }
            #endif
            try await executarAtalho(payload.markdown)
        case .webhook:
            try await postar(payload, id: nota.id)
        }
    }

    #if os(macOS)
    private func executarComando(_ markdown: String, id: UUID) async throws {
        guard let caminho = comandos[destino.rawValue], FileManager.default.isExecutableFile(atPath: caminho) else {
            throw Falha("Escolha um comando executável em Ajustes.")
        }
        let pasta = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: pasta) }
        let arquivo = pasta.appending(path: "\(id.uuidString).md")
        try Data(markdown.utf8).write(to: arquivo, options: .atomic)
        let codigo: Int32 = try await withCheckedThrowingContinuation { continuacao in
            let comando = Process()
            comando.executableURL = URL(fileURLWithPath: caminho)
            comando.arguments = [arquivo.path]
            comando.standardOutput = FileHandle.nullDevice
            comando.standardError = FileHandle.nullDevice
            comando.terminationHandler = { continuacao.resume(returning: $0.terminationStatus) }
            do { try comando.run() }
            catch { continuacao.resume(throwing: error) }
        }
        guard codigo == 0 else { throw Falha("O comando terminou com código \(codigo).") }
    }
    #endif

    private func escrever(_ markdown: String, id: UUID) throws {
        guard let bookmark = preferencias.data(forKey: "envio.pasta") else {
            throw Falha("Escolha uma pasta para os arquivos Markdown.")
        }
        var desatualizado = false
        #if os(macOS)
        let opcoes: URL.BookmarkResolutionOptions = [.withSecurityScope, .withoutUI]
        #else
        let opcoes: URL.BookmarkResolutionOptions = .withoutUI
        #endif
        let pasta = try URL(resolvingBookmarkData: bookmark, options: opcoes,
                            relativeTo: nil, bookmarkDataIsStale: &desatualizado)
        let acessou = pasta.startAccessingSecurityScopedResource()
        defer { if acessou { pasta.stopAccessingSecurityScopedResource() } }
        #if os(iOS)
        guard acessou else { throw Falha("Escolha a pasta novamente para restaurar o acesso.") }
        #endif
        if desatualizado { try escolherPasta(pasta, renovar: true) }
        let arquivo = pasta.appending(path: "\(id.uuidString).md")
        var falhaCoordenacao: NSError?
        var falhaEscrita: (any Error)?
        NSFileCoordinator().coordinate(writingItemAt: arquivo, options: .forReplacing,
                                       error: &falhaCoordenacao) { url in
            do { try Data(markdown.utf8).write(to: url, options: .atomic) }
            catch { falhaEscrita = error }
        }
        if let falha = falhaCoordenacao { throw falha }
        if let falha = falhaEscrita { throw falha }
    }

    private func postar(_ payload: PayloadNota, id: UUID) async throws {
        guard let url = URL(string: urlWebhook.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil else {
            throw Falha("Informe uma URL HTTPS válida para o webhook.")
        }
        var pedido = URLRequest(url: url, timeoutInterval: 30)
        pedido.httpMethod = "POST"
        pedido.httpBody = try payload.json()
        pedido.setValue("application/json", forHTTPHeaderField: "Content-Type")
        pedido.setValue(id.uuidString, forHTTPHeaderField: "Idempotency-Key")
        if let chave = try Keychain.ler(Self.contaChave), !chave.isEmpty {
            pedido.setValue("Bearer \(chave)", forHTTPHeaderField: "Authorization")
        }
        let (_, resposta) = try await URLSession.shared.data(for: pedido, delegate: SemRedirecionamento())
        guard let http = resposta as? HTTPURLResponse else { throw Falha("Resposta inválida do webhook.") }
        guard (200..<300).contains(http.statusCode) else { throw Falha("Webhook retornou HTTP \(http.statusCode).") }
    }

    private func executarAtalho(_ texto: String) async throws {
        let nome = atalhoSelecionado.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nome.isEmpty else { throw Falha("Informe o nome do atalho.") }
        let token = UUID()
        #if os(macOS)
        let retorno = "wsprnotes-mac"
        #else
        let retorno = "wsprnotes"
        #endif
        var componentes = URLComponents()
        componentes.scheme = "shortcuts"
        componentes.host = "x-callback-url"
        componentes.path = "/run-shortcut"
        componentes.queryItems = [
            URLQueryItem(name: "name", value: nome),
            URLQueryItem(name: "input", value: "text"),
            URLQueryItem(name: "text", value: texto)
        ] + ["success", "cancel", "error"].map { resultado in
            URLQueryItem(name: "x-\(resultado)", value: "\(retorno)://atalhos/\(token.uuidString)/\(resultado)")
        }
        guard let url = componentes.url else { throw Falha("Não foi possível montar o link do atalho.") }

        try await withCheckedThrowingContinuation { (continuacao: CheckedContinuation<Void, any Error>) in
            callbacks[token] = continuacao
            Task {
                #if os(macOS)
                let abriu = NSWorkspace.shared.open(url)
                #else
                let abriu = await UIApplication.shared.open(url)
                #endif
                if !abriu {
                    callbacks.removeValue(forKey: token)?.resume(throwing: Falha("Não foi possível abrir o Atalhos."))
                }
            }
            Task {
                try? await Task.sleep(for: .seconds(90))
                callbacks.removeValue(forKey: token)?.resume(throwing: Falha("O Atalhos não confirmou o envio."))
            }
        }
    }

    func receberRetorno(_ url: URL) {
        let partes = url.pathComponents
        guard url.host == "atalhos", partes.count == 3, let token = UUID(uuidString: partes[1]),
              let callback = callbacks.removeValue(forKey: token) else { return }
        switch partes[2] {
        case "success":
            callback.resume()
        case "cancel":
            callback.resume(throwing: Falha("A execução do atalho foi cancelada."))
        default:
            let detalhe = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "errorMessage" })?.value
            callback.resume(throwing: Falha(detalhe ?? "O atalho retornou um erro."))
        }
    }

    private struct Falha: LocalizedError {
        let errorDescription: String?
        init(_ mensagem: String) { errorDescription = mensagem }
    }
}

private final class SemRedirecionamento: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        nil
    }
}

struct NotaPronta: AppIntent {
    static let title: LocalizedStringResource = "Nota pronta"
    static let description = IntentDescription("Extrai o texto do JSON recebido do Wspr Notes.")

    @Parameter(title: "JSON da nota")
    var entrada: String

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let payload = try decoder.decode(PayloadNota.self, from: Data(entrada.utf8))
        return .result(value: payload.texto)
    }
}
