import AppIntents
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
        case atalhos = "Atalhos"
        case webhook = "Webhook"

        var id: Self { self }
    }

    private static let contaChave = "wspr-notes-webhook"
    private let preferencias = UserDefaults.standard
    private var callbacks: [UUID: CheckedContinuation<Void, any Error>] = [:]
    private(set) var emEnvio: Set<UUID> = []
    private(set) var erros: [String: String] = UserDefaults.standard
        .dictionary(forKey: "envio.erros") as? [String: String] ?? [:]

    var ativo = UserDefaults.standard.bool(forKey: "envio.ativo") {
        didSet { preferencias.set(ativo, forKey: "envio.ativo") }
    }
    var destino = Destino(rawValue: UserDefaults.standard.string(forKey: "envio.destino") ?? "") ?? .pasta {
        didSet { preferencias.set(destino.rawValue, forKey: "envio.destino") }
    }
    private(set) var nomePasta = UserDefaults.standard.string(forKey: "envio.nomePasta") ?? ""
    var nomeAtalho = UserDefaults.standard.string(forKey: "envio.atalho") ?? "" {
        didSet { preferencias.set(nomeAtalho, forKey: "envio.atalho") }
    }
    var urlWebhook = UserDefaults.standard.string(forKey: "envio.webhook") ?? "" {
        didSet { preferencias.set(urlWebhook, forKey: "envio.webhook") }
    }

    func lerChave() throws -> String { try Keychain.ler(Self.contaChave) ?? "" }

    func salvarChave(_ chave: String) throws {
        try Keychain.salvar(chave.trimmingCharacters(in: .whitespacesAndNewlines), conta: Self.contaChave)
    }

    func escolherPasta(_ url: URL) throws {
        let acessou = url.startAccessingSecurityScopedResource()
        defer { if acessou { url.stopAccessingSecurityScopedResource() } }
        #if os(macOS)
        let dados = try url.bookmarkData(options: .withSecurityScope)
        #else
        guard acessou else { throw Falha("O app perdeu acesso à pasta.") }
        let dados = try url.bookmarkData(options: .minimalBookmark)
        #endif
        preferencias.set(dados, forKey: "envio.pasta")
        nomePasta = url.lastPathComponent
        preferencias.set(nomePasta, forKey: "envio.nomePasta")
    }

    func enviar(_ nota: Nota) async {
        guard ativo, emEnvio.insert(nota.id).inserted else { return }
        defer { emEnvio.remove(nota.id) }
        do {
            try await entregar(nota)
            erros[nota.id.uuidString] = nil
        } catch {
            erros[nota.id.uuidString] = error.localizedDescription
        }
        preferencias.set(erros, forKey: "envio.erros")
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
            try await executarAtalho(payload)
        case .webhook:
            try await postar(payload, id: nota.id)
        }
    }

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
        if desatualizado { try escolherPasta(pasta) }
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

    private func executarAtalho(_ payload: PayloadNota) async throws {
        let nome = nomeAtalho.trimmingCharacters(in: .whitespacesAndNewlines)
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
            URLQueryItem(name: "text", value: String(decoding: try payload.json(), as: UTF8.self))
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
