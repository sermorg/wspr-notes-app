import CryptoKit
import DeviceCheck
import Foundation
import WsprCore

@MainActor
final class ModeloRemoto: ModeloLocal {
    static let preferencia = "modeloGrande"
    private static let chave = "ia.appAttest.key"
    private static let registrada = "ia.appAttest.servidor"
    private static let sessao = URLSession(configuration: .ephemeral, delegate: SemRedirecionamento(), delegateQueue: nil)
    var usouModeloLocal = false

    private struct Pedido: Encodable {
        struct Historico: Encodable {
            let pergunta: String
            let trocas: [ContextoModelo.Troca]
        }
        let acao: String
        let texto: String
        let historico: Historico?
    }

    private struct Desafio: Decodable { let desafio: String }
    private struct Registro: Encodable { let chave: String; let desafio: String; let atestado: String }
    private struct Resposta: Decodable { let resposta: String }

    func responder(ao prompt: String) async throws -> String {
        throw Indisponivel()
    }

    func responder(nota: Nota, instrucao: String) async throws -> String {
        do {
            return try await remoto(nota: nota, instrucao: instrucao)
        } catch {
            try Task.checkCancellation()
            guard let local = modeloDisponivel() else { throw Indisponivel() }
            usouModeloLocal = true
            return try await local.responder(nota: nota, instrucao: instrucao)
        }
    }

    private func remoto(nota: Nota, instrucao: String) async throws -> String {
        let configurada = Bundle.main.object(forInfoDictionaryKey: "WSPRIAURL") as? String
        guard let url = URL(string: configurada ?? "https://api.wsprnotes.com/api/v1/ia"),
              url.scheme == "https", url.host != nil else { throw Indisponivel() }

        let resumir = instrucao == Nota.pedidoResumo
        var saldo = 40_000 - nota.texto.utf16.count - (resumir ? 0 : instrucao.utf16.count)
        guard saldo >= 0 else { throw Indisponivel() }
        var recentes: [ContextoModelo.Troca] = []
        if !resumir {
            for troca in nota.historico.suffix(4).reversed() {
                let custo = troca.pergunta.utf16.count + troca.resposta.utf16.count
                guard custo <= saldo else { break }
                recentes.append(troca)
                saldo -= custo
            }
        }
        let historico: Pedido.Historico? = resumir ? nil : .init(pergunta: instrucao, trocas: recentes.reversed())
        let pedido = Pedido(acao: resumir ? "resumir" : "chat", texto: nota.texto, historico: historico)
        let corpo = try JSONEncoder().encode(pedido)
        var requisicao = Self.requisicao(url, corpo: corpo)
        let attest = DCAppAttestService.shared
        if attest.isSupported {
            let chave = try await registrar(attest, url: url)
            do {
                let assinatura = try await attest.generateAssertion(chave, clientDataHash: Data(SHA256.hash(data: corpo)))
                requisicao.setValue(chave, forHTTPHeaderField: "X-App-Attest-Key")
                requisicao.setValue(assinatura.base64EncodedString(), forHTTPHeaderField: "X-App-Attest-Assertion")
            } catch let erro as DCError where erro.code == .invalidKey {
                UserDefaults.standard.removeObject(forKey: Self.chave)
                UserDefaults.standard.removeObject(forKey: Self.registrada)
                throw erro
            }
        } else {
            #if os(macOS)
            guard DCDevice.current.isSupported else { throw Indisponivel() }
            let token = try await DCDevice.current.generateToken()
            requisicao.setValue(token.base64EncodedString(), forHTTPHeaderField: "X-DeviceCheck-Token")
            #else
            throw Indisponivel()
            #endif
        }
        let (dados, status) = try await Self.enviar(requisicao)
        if status == 401 { UserDefaults.standard.removeObject(forKey: Self.registrada) }
        guard status == 200 else { throw Indisponivel() }
        let resposta = try JSONDecoder().decode(Resposta.self, from: dados).resposta
        guard !resposta.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw Indisponivel() }
        return resposta
    }

    private func registrar(_ attest: DCAppAttestService, url: URL) async throws -> String {
        let defaults = UserDefaults.standard
        let chave: String
        if let existente = defaults.string(forKey: Self.chave) {
            chave = existente
        } else {
            chave = try await attest.generateKey()
            defaults.set(chave, forKey: Self.chave)
        }
        if defaults.string(forKey: Self.registrada) == url.absoluteString { return chave }

        let registroURL = url.appending(path: "registro")
        let (dados, status) = try await Self.enviar(Self.requisicao(registroURL, corpo: Data("{}".utf8)))
        guard status == 200 else { throw Indisponivel() }
        let desafio = try JSONDecoder().decode(Desafio.self, from: dados).desafio
        let atestado: Data
        do {
            atestado = try await attest.attestKey(chave, clientDataHash: Data(SHA256.hash(data: Data(desafio.utf8))))
        } catch let erro as DCError where erro.code != .serverUnavailable {
            defaults.removeObject(forKey: Self.chave)
            throw erro
        }
        let corpo = try JSONEncoder().encode(Registro(chave: chave, desafio: desafio, atestado: atestado.base64EncodedString()))
        let (_, statusRegistro) = try await Self.enviar(Self.requisicao(registroURL, corpo: corpo))
        guard statusRegistro == 204 else { throw Indisponivel() }
        defaults.set(url.absoluteString, forKey: Self.registrada)
        return chave
    }

    private static func requisicao(_ url: URL, corpo: Data) -> URLRequest {
        var requisicao = URLRequest(url: url, timeoutInterval: 15)
        requisicao.httpMethod = "POST"
        requisicao.httpBody = corpo
        requisicao.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return requisicao
    }

    private static func enviar(_ requisicao: URLRequest) async throws -> (Data, Int) {
        let (dados, resposta) = try await sessao.data(for: requisicao)
        guard let http = resposta as? HTTPURLResponse else { throw Indisponivel() }
        return (dados, http.statusCode)
    }

    private struct Indisponivel: LocalizedError {
        var errorDescription: String? { "O modelo grande está indisponível. A edição local precisa de Apple Intelligence." }
    }
}

private final class SemRedirecionamento: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
