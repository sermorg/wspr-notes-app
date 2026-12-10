import Foundation
import XCTest
@testable import WsprCore

final class NotaTests: XCTestCase {
    @MainActor
    func testPromptUsaNotaAtualEInstrucao() async throws {
        let nota = try Nota(transcricao: "  Preparar reunião amanhã.  ")
        let modelo = ModeloFalso(resposta: "  Reunião amanhã.  ")
        let revisada = try await nota.aplicando("  resuma  ", com: modelo)

        XCTAssertEqual(nota.texto, "Preparar reunião amanhã.")
        XCTAssertEqual(revisada.original, nota.texto)
        XCTAssertEqual(revisada.texto, "Reunião amanhã.")
        XCTAssertEqual(revisada.versoes.last?.instrucao, "resuma")
        XCTAssertEqual(modelo.prompts, [nota.prompt(para: "resuma")])
        XCTAssertTrue(modelo.prompts[0].contains("<nota>\nPreparar reunião amanhã.\n</nota>"))
        XCTAssertTrue(modelo.prompts[0].contains("<instrucao>\nresuma\n</instrucao>"))

        _ = try await revisada.aplicando("deixe formal", com: modelo)
        XCTAssertTrue(modelo.prompts[1].contains("<nota>\nReunião amanhã.\n</nota>"))
    }

    @MainActor
    func testDesfazerSegueAVersaoAnteriorEPreservaHistorico() async throws {
        let original = try Nota(transcricao: "Original")
        let primeira = try await original.aplicando("resuma", com: ModeloFalso(resposta: "Resumo"))
        var segunda = try await primeira.aplicando("formal", com: ModeloFalso(resposta: "Formal"))
        segunda.desfazer()
        XCTAssertEqual(segunda.texto, "Resumo")
        segunda.desfazer()
        segunda.desfazer()
        XCTAssertFalse(segunda.podeDesfazer)

        var terceira = try await segunda.aplicando("liste", com: ModeloFalso(resposta: "Lista"))
        XCTAssertEqual(terceira.versoes.map(\.texto), ["Original", "Resumo", "Formal", "Lista"])
        terceira.desfazer()
        XCTAssertEqual(terceira.texto, "Original")
    }

    @MainActor
    func testInstrucaoETextoVazios() async throws {
        XCTAssertThrowsError(try Nota(transcricao: " \n"))
        let nota = try Nota(transcricao: "Original")
        let modelo = ModeloFalso(resposta: " \n")
        do {
            _ = try await nota.aplicando(" \n", com: modelo)
            XCTFail("Uma instrução vazia deve falhar.")
        } catch ErroNota.instrucaoVazia {}
        XCTAssertTrue(modelo.prompts.isEmpty)
        do {
            _ = try await nota.aplicando("resuma", com: modelo)
            XCTFail("Uma resposta vazia deve falhar.")
        } catch ErroNota.textoVazio {}
        XCTAssertEqual(nota.versoes.count, 1)
    }

    @MainActor
    func testArquivoPreservaVersoesDesfazerEBusca() async throws {
        let pasta = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: pasta) }
        let arquivo = ArquivoNotas(url: pasta.appendingPathComponent("notas.json"))
        XCTAssertTrue(try arquivo.carregar().isEmpty)

        let original = try Nota(transcricao: "Reunião de orçamento.", criadaEm: Date(timeIntervalSince1970: 100))
        let resumo = try await original.aplicando("resuma", com: ModeloFalso(resposta: "Rever valores"))
        try arquivo.salvar([resumo])

        var nota = try XCTUnwrap(arquivo.carregar().first)
        XCTAssertEqual(nota.id, original.id)
        XCTAssertEqual(nota.criadaEm, original.criadaEm)
        XCTAssertEqual(nota.texto, "Rever valores")
        XCTAssertTrue(nota.corresponde(a: " REUNIAO "))
        XCTAssertTrue(nota.corresponde(a: "valores"))
        XCTAssertFalse(nota.corresponde(a: "relatório"))

        nota.desfazer()
        try arquivo.salvar([nota])
        let recarregada = try XCTUnwrap(arquivo.carregar().first)
        XCTAssertEqual(recarregada.texto, original.texto)
        XCTAssertEqual(recarregada.versoes.count, 2)
    }
}

@MainActor
private final class ModeloFalso: ModeloLocal {
    private let resposta: String
    private(set) var prompts: [String] = []

    init(resposta: String) { self.resposta = resposta }

    func responder(ao prompt: String) async throws -> String {
        prompts.append(prompt)
        return resposta
    }
}
