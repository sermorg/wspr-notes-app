import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import XCTest
@testable import WsprCore

@MainActor
final class WsprCoreTests: XCTestCase {
    func testGrokEWebhook() async throws {
        let url = try XCTUnwrap(URL(string: "https://example.test/rotina"))
        for destino in [Destino.grokBot(urlDaRotina: url), .webhook(url: url)] {
            let recado = try recadoTranscrito(destino)
            let pedido = try Requisicoes.montar(recado)
            XCTAssertEqual(pedido.url, url)
            XCTAssertEqual(pedido.httpMethod, "POST")
            XCTAssertEqual(pedido.value(forHTTPHeaderField: "Content-Type"), "application/json")
            XCTAssertEqual(pedido.value(forHTTPHeaderField: "Idempotency-Key"), recado.id.uuidString)
            let corpo = try json(pedido)
            XCTAssertEqual(corpo as? [String: String], [
                "id": recado.id.uuidString, "texto": "Marque a reunião.", "instrucao": Recado.instrucaoPadrao,
                "criadoEm": "1970-01-01T00:00:00Z", "idioma": "pt-BR"
            ])
        }
    }

    func testClaude() async throws {
        let recado = try recadoTranscrito(.claude(modelo: Destino.modeloClaude))
        let chave = UUID().uuidString
        let pedido = try Requisicoes.montar(recado, apiKey: chave)
        XCTAssertEqual(pedido.url?.absoluteString, "https://api.anthropic.com/v1/messages")
        XCTAssertEqual(pedido.httpMethod, "POST")
        XCTAssertEqual(pedido.value(forHTTPHeaderField: "x-api-key"), chave)
        XCTAssertEqual(pedido.value(forHTTPHeaderField: "anthropic-version"), "2023-06-01")
        let corpo = try json(pedido)
        XCTAssertEqual(corpo["model"] as? String, "claude-sonnet-4-5")
        XCTAssertEqual(corpo["max_tokens"] as? Int, 2048)
        XCTAssertEqual(corpo["system"] as? String, Recado.instrucaoPadrao)
        XCTAssertEqual(corpo["messages"] as? [[String: String]], [["role": "user", "content": "Marque a reunião."]])
    }

    func testOpenAI() async throws {
        let recado = try recadoTranscrito(.openAI(modelo: Destino.modeloOpenAI))
        let chave = UUID().uuidString
        let pedido = try Requisicoes.montar(recado, apiKey: chave)
        XCTAssertEqual(pedido.url?.absoluteString, "https://api.openai.com/v1/responses")
        XCTAssertEqual(pedido.httpMethod, "POST")
        XCTAssertEqual(pedido.value(forHTTPHeaderField: "Authorization"), "Bearer \(chave)")
        let corpo = try json(pedido)
        XCTAssertEqual(corpo["model"] as? String, "gpt-5-mini")
        XCTAssertEqual(corpo["instructions"] as? String, Recado.instrucaoPadrao)
        XCTAssertEqual(corpo["input"] as? String, "Marque a reunião.")
        XCTAssertEqual(corpo["store"] as? Bool, false)
    }

    func testConfiguracaoAusente() async throws {
        let recado = try recadoTranscrito(.grokBot(urlDaRotina: nil))
        XCTAssertThrowsError(try Requisicoes.montar(recado)) { erro in
            guard case Requisicoes.Erro.urlInvalida = erro else { return XCTFail("\(erro)") }
        }
        let claude = try recadoTranscrito(.claude(modelo: Destino.modeloClaude))
        XCTAssertThrowsError(try Requisicoes.montar(claude)) { erro in
            guard case Requisicoes.Erro.faltaChave = erro else { return XCTFail("\(erro)") }
        }
    }

    func testResultadosDasAPIs() async throws {
        let url = try XCTUnwrap(URL(string: "https://example.test"))
        let ok = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
        let claude = Data(#"{"content":[{"type":"text","text":"Feito."}]}"#.utf8)
        let openAI = Data(#"{"output":[{"type":"reasoning"},{"type":"message","content":[{"type":"output_text","text":"Feito."}]}]}"#.utf8)
        let webhook = Data(#"{"resultado":"Feito."}"#.utf8)
        XCTAssertEqual(try Requisicoes.resultado(claude, resposta: ok, destino: .claude(modelo: "")), "Feito.")
        XCTAssertEqual(try Requisicoes.resultado(openAI, resposta: ok, destino: .openAI(modelo: "")), "Feito.")
        XCTAssertEqual(try Requisicoes.resultado(webhook, resposta: ok, destino: .webhook(url: url)), "Feito.")
        XCTAssertNil(try Requisicoes.resultado(Data(), resposta: ok, destino: .grokBot(urlDaRotina: url)))
        let falha = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 503, httpVersion: nil, headerFields: nil))
        XCTAssertThrowsError(try Requisicoes.resultado(webhook, resposta: falha, destino: .webhook(url: url)))
    }

    func testIdempotenciaEPersistencia() async throws {
        let pasta = pastaTemporaria()
        defer { try? FileManager.default.removeItem(at: pasta) }
        let fila = try Fila(pasta: pasta)
        let recado = criarRecado(.openAI(modelo: "meu-modelo"))
        async let primeira = fila.inserir(recado)
        async let segunda = fila.inserir(recado)
        let insercoes = try await [primeira, segunda]
        XCTAssertEqual(insercoes.filter { $0 }.count, 1)
        try await fila.atualizar(recado.id, para: .transcrevendo)
        try await fila.atualizar(recado.id, para: .enviando, transcricao: "Marque a reunião.")
        let salvo = try await fila.atualizar(recado.id, para: .semInternet)
        let arquivo = pasta.appendingPathComponent("fila.json")
        XCTAssertEqual(try JSONDecoder().decode([Recado].self, from: Data(contentsOf: arquivo)), [salvo])

        let reaberta = try Fila(pasta: pasta)
        let duplicado = try await reaberta.inserir(recado)
        XCTAssertFalse(duplicado)
        let recuperados = await reaberta.recados()
        XCTAssertEqual(recuperados, [salvo])
        let reenvio = try await reaberta.atualizar(recado.id, para: .enviando)
        XCTAssertEqual(reenvio.transcricao, "Marque a reunião.")
    }

    func testTransicoes() async throws {
        let pasta = pastaTemporaria()
        defer { try? FileManager.default.removeItem(at: pasta) }
        let fila = try Fila(pasta: pasta)
        let recado = criarRecado(.webhook(url: nil))
        try await fila.inserir(recado)
        do {
            try await fila.atualizar(recado.id, para: .enviando)
            XCTFail("O recado precisa de uma transcrição antes de enviar.")
        } catch Fila.Erro.transicaoInvalida {}
        try await fila.atualizar(recado.id, para: .transcrevendo)
        try await fila.atualizar(recado.id, para: .erro, erro: "Sem permissão")
        let reiniciado = try await fila.atualizar(recado.id, para: .gravado, idioma: "en-US")
        XCTAssertNil(reiniciado.detalheErro)
        XCTAssertEqual(reiniciado.idioma, "en-US")
        try await fila.atualizar(recado.id, para: .transcrevendo)
        try await fila.atualizar(recado.id, para: .enviando, transcricao: "Marque a reunião.")
        try await fila.atualizar(recado.id, para: .erro, erro: "Erro HTTP")
        try await fila.atualizar(recado.id, para: .gravado)
        let novoEnvio = try await fila.atualizar(recado.id, para: .enviando)
        XCTAssertEqual(novoEnvio.transcricao, "Marque a reunião.")
        let enviado = try await fila.atualizar(recado.id, para: .enviado, resultado: "Feito.")
        XCTAssertEqual(enviado.resultado, "Feito.")
        do {
            try await fila.atualizar(recado.id, para: .gravado)
            XCTFail("Um recado concluído deve permanecer enviado.")
        } catch Fila.Erro.transicaoInvalida {}
    }

    func testJSONCorrompidoPreservado() async throws {
        let pasta = pastaTemporaria()
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let arquivo = pasta.appendingPathComponent("fila.json")
        let dados = Data("incompleto".utf8)
        try dados.write(to: arquivo)
        XCTAssertThrowsError(try Fila(pasta: pasta))
        XCTAssertEqual(try Data(contentsOf: arquivo), dados)
    }

    private func pastaTemporaria() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    private func criarRecado(_ destino: Destino) -> Recado {
        Recado(criadoEm: Date(timeIntervalSince1970: 0), duracao: 4.2, arquivoAudio: "teste.m4a", destino: destino)
    }

    private func recadoTranscrito(_ destino: Destino) throws -> Recado {
        var recado = criarRecado(destino)
        try recado.atualizar(para: .transcrevendo, transcricao: nil, resultado: nil, erro: nil, destino: nil)
        try recado.atualizar(
            para: .enviando, transcricao: "Marque a reunião.", resultado: nil, erro: nil, destino: nil
        )
        return recado
    }

    private func json(_ pedido: URLRequest) throws -> [String: Any] {
        let corpo = try XCTUnwrap(pedido.httpBody)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: corpo) as? [String: Any])
    }
}
