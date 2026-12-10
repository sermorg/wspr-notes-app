import Foundation

public enum ContextoModelo {
    public static let entrada = 2_500
    public static let saida = 1_000

    public struct Troca: Sendable, Encodable {
        public let pergunta: String
        public let resposta: String

        public init(pergunta: String, resposta: String) {
            self.pergunta = pergunta
            self.resposta = resposta
        }

        fileprivate var texto: String { "Instrução: \(pergunta)\nResposta: \(resposta)\n\n" }
    }

    public static func tokens(_ texto: String) -> Int { (texto.count + 2) / 3 }

    public static func partes(_ texto: String, limite: Int) -> [String] {
        precondition(limite > 0)
        var partes: [String] = []
        var inicio = texto.startIndex
        while inicio < texto.endIndex {
            let fim = texto.index(inicio, offsetBy: limite * 3, limitedBy: texto.endIndex) ?? texto.endIndex
            if fim == texto.endIndex {
                partes.append(String(texto[inicio..<fim]))
                break
            }
            var frase: String.Index?
            var palavra: String.Index?
            var pontuacao = false
            for indice in texto[inicio..<fim].indices {
                let caractere = texto[indice]
                if caractere.isWhitespace {
                    if pontuacao || caractere.isNewline { frase = indice }
                    palavra = indice
                    pontuacao = false
                } else if !"\"”’»)]".contains(caractere) {
                    pontuacao = ".!?…".contains(caractere)
                }
            }
            let corte = [frase, palavra].compactMap { $0 }.first { $0 > inicio } ?? fim
            partes.append(String(texto[inicio..<corte]))
            inicio = corte
        }
        return partes
    }

    // Cada rodada intermediária comprime pelo menos pela metade, mesmo se o modelo
    // devolver mais texto que o solicitado.
    @MainActor
    public static func reduzir(
        _ parciais: [String], limite: Int,
        combinar: (String, Int) async throws -> String
    ) async throws -> String {
        let texto = parciais.filter { !$0.isEmpty }.joined(separator: "\n\n")
        if tokens(texto) <= limite {
            return String(try await combinar(texto, min(saida, limite)).prefix(limite * 3))
        }
        var proximos: [String] = []
        for parte in partes(texto, limite: limite) {
            let maximo = parte.count / 2
            let resumo = try await combinar(parte, min(saida, max(1, maximo / 3)))
            proximos.append(String(resumo.prefix(max(0, maximo - 2))))
        }
        return try await reduzir(proximos, limite: limite, combinar: combinar)
    }

    public static func prompt(nota: String, pergunta: String) -> String {
        "<nota>\n\(nota)\n</nota>\n\n<instrucao>\n\(pergunta)\n</instrucao>"
    }

    public static func podar(
        sistema: String, nota: String, historico: [Troca], pergunta: String,
        limite: Int = entrada
    ) -> [Troca]? {
        var saldo = limite - tokens(sistema) - tokens(prompt(nota: nota, pergunta: pergunta))
        guard saldo >= 0 else { return nil }
        var recentes: [Troca] = []
        if !historico.isEmpty { saldo -= tokens("<historico>\n</historico>\n\n") }
        for troca in historico.reversed() {
            let custo = tokens(troca.texto)
            guard custo <= saldo else { break }
            recentes.append(troca)
            saldo -= custo
        }
        return recentes.reversed()
    }

    public static func prompt(nota: String, historico: [Troca], pergunta: String) -> String {
        let atual = prompt(nota: nota, pergunta: pergunta)
        guard !historico.isEmpty else { return atual }
        return "<historico>\n\(historico.map(\.texto).joined())</historico>\n\n" + atual
    }
}
