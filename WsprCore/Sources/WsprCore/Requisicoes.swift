import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum Requisicoes {
    public enum Erro: LocalizedError {
        case semTranscricao, urlInvalida, faltaChave, respostaInvalida, http(Int)

        public var errorDescription: String? {
            switch self {
            case .semTranscricao: "O recado está sem transcrição."
            case .urlInvalida: "Preencha a URL HTTPS do destino nos Ajustes."
            case .faltaChave: "Preencha a chave da API nos Ajustes."
            case .respostaInvalida: "O destino retornou uma resposta inválida."
            case .http(let status): "O destino retornou HTTP \(status)."
            }
        }
    }

    public static func montar(_ recado: Recado, apiKey: String? = nil) throws -> URLRequest {
        guard let texto = recado.transcricao else { throw Erro.semTranscricao }
        let url: URL
        let corpo: [String: Any]
        var headers: [String: String] = ["Content-Type": "application/json"]
        switch recado.destino {
        case .grokBot(let destino), .webhook(let destino):
            guard let destino, destino.scheme?.lowercased() == "https", destino.host != nil else {
                throw Erro.urlInvalida
            }
            url = destino
            headers["Idempotency-Key"] = recado.id.uuidString
            corpo = [
                "id": recado.id.uuidString, "texto": texto, "instrucao": recado.instrucao,
                "criadoEm": ISO8601DateFormatter().string(from: recado.criadoEm), "idioma": recado.idioma
            ]
        case .claude(let modelo):
            guard let apiKey, !apiKey.isEmpty else { throw Erro.faltaChave }
            url = URL(string: "https://api.anthropic.com/v1/messages")!
            headers["x-api-key"] = apiKey
            headers["anthropic-version"] = "2023-06-01"
            corpo = [
                "model": modelo, "max_tokens": 2048, "system": recado.instrucao,
                "messages": [["role": "user", "content": texto]]
            ]
        case .openAI(let modelo):
            guard let apiKey, !apiKey.isEmpty else { throw Erro.faltaChave }
            url = URL(string: "https://api.openai.com/v1/responses")!
            headers["Authorization"] = "Bearer \(apiKey)"
            corpo = ["model": modelo, "instructions": recado.instrucao, "input": texto, "store": false]
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.allHTTPHeaderFields = headers
        request.httpBody = try JSONSerialization.data(withJSONObject: corpo)
        return request
    }

    public static func resultado(_ dados: Data, resposta: URLResponse, destino: Destino) throws -> String? {
        guard let http = resposta as? HTTPURLResponse else { throw Erro.respostaInvalida }
        guard (200..<300).contains(http.statusCode) else { throw Erro.http(http.statusCode) }
        let json = (try? JSONSerialization.jsonObject(with: dados)) as? [String: Any]
        switch destino {
        case .claude:
            guard let blocos = json?["content"] as? [[String: Any]] else { throw Erro.respostaInvalida }
            return blocos.compactMap { $0["text"] as? String }.joined(separator: "\n")
        case .openAI:
            guard let saidas = json?["output"] as? [[String: Any]] else { throw Erro.respostaInvalida }
            return saidas.flatMap { $0["content"] as? [[String: Any]] ?? [] }
                .compactMap { $0["text"] as? String }.joined(separator: "\n")
        case .grokBot, .webhook:
            let texto = json?["resultado"] as? String ?? String(data: dados, encoding: .utf8)
            return texto?.isEmpty == false ? texto : nil
        }
    }
}
