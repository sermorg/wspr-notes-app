import XCTest
@testable import WsprCore

final class ContextoModeloTests: XCTestCase {
    func testTranscricaoDeTrintaMinutos() {
        let frase = "Hoje a equipe revisou as notas e organizou os próximos passos da entrega com calma."
        let texto = Array(repeating: frase, count: 300).joined(separator: " ")
        XCTAssertEqual(texto.split(separator: " ").count, 4_500)
        let partes = ContextoModelo.partes(texto, limite: ContextoModelo.entrada)
        XCTAssertGreaterThan(partes.count, 1)
        XCTAssertEqual(partes.joined(), texto)
        for parte in partes {
            XCTAssertLessThanOrEqual(ContextoModelo.tokens(parte), ContextoModelo.entrada)
            XCTAssertTrue(parte.hasSuffix("."))
        }
    }

    func testFraseMaiorQueParte() {
        let texto = String(repeating: "á", count: 240) + " fim."
        let partes = ContextoModelo.partes(texto, limite: 10)
        XCTAssertEqual(partes.joined(), texto)
        XCTAssertTrue(partes.allSatisfy { ContextoModelo.tokens($0) <= 10 })
    }

    @MainActor
    func testReducaoTerminaMesmoComModeloQueIgnoraLimite() async throws {
        var chamadas = 0
        let resposta = try await ContextoModelo.reduzir(
            Array(repeating: String(repeating: "frase. ", count: 120), count: 8), limite: 100
        ) { trecho, saida in
            chamadas += 1
            XCTAssertLessThanOrEqual(ContextoModelo.tokens(trecho), 100)
            XCTAssertLessThanOrEqual(saida, 100)
            return String(repeating: "resumo. ", count: 60)
        }
        XCTAssertGreaterThan(chamadas, 1)
        XCTAssertLessThan(chamadas, 100)
        XCTAssertLessThanOrEqual(ContextoModelo.tokens(resposta), 100)
    }

    func testPodaMantemTrocasRecentesEUltimaPergunta() throws {
        let sistema = "Ajude a editar a nota."
        let nota = "A nota já contém a informação importante."
        let pergunta = "Qual é a última pergunta?"
        let historico = [
            ContextoModelo.Troca(pergunta: "Pergunta antiga", resposta: String(repeating: "texto ", count: 120)),
            ContextoModelo.Troca(pergunta: "Pergunta recente", resposta: "Resposta curta.")
        ]
        let recentes = try XCTUnwrap(ContextoModelo.podar(
            sistema: sistema, nota: nota, historico: historico, pergunta: pergunta, limite: 100
        ))
        let prompt = ContextoModelo.prompt(nota: nota, historico: recentes, pergunta: pergunta)
        XCTAssertEqual(recentes.map(\.pergunta), ["Pergunta recente"])
        XCTAssertTrue(prompt.contains(nota))
        XCTAssertTrue(prompt.contains(pergunta))
        XCTAssertLessThanOrEqual(ContextoModelo.tokens(sistema) + ContextoModelo.tokens(prompt), 100)
    }
}
