import Foundation
import WsprCore

#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26, macOS 26, *)
struct ModeloApple: ModeloLocal {
    func responder(ao prompt: String) async throws -> String {
        try await processar(prompt, sistema: "Responda em português do Brasil.",
                            instrucao: "Atenda ao pedido.", limite: ContextoModelo.entrada)
    }

    func responder(nota: Nota, instrucao: String) async throws -> String {
        let historico = nota.historico
        do {
            return try await editar(nota.texto, historico: historico, instrucao: instrucao,
                                    limite: ContextoModelo.entrada)
        } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
            return try await editar(nota.texto, historico: historico, instrucao: instrucao,
                                    limite: 1_500)
        }
    }

    private func editar(
        _ nota: String, historico: [ContextoModelo.Troca], instrucao: String, limite: Int
    ) async throws -> String {
        let sistema = Nota.sistema
        var texto = nota
        if ContextoModelo.podar(sistema: sistema, nota: texto, historico: historico,
                                pergunta: instrucao, limite: limite) == nil {
            if instrucao == Nota.pedidoResumo {
                return try await processar(texto, sistema: sistema, instrucao: instrucao, limite: limite)
            }
            let espaco = limite - ContextoModelo.tokens(sistema)
                - ContextoModelo.tokens(ContextoModelo.prompt(nota: "", pergunta: instrucao)) - 1
            guard espaco > 0 else { throw InstrucaoLonga() }
            texto = try await processar(texto, sistema: sistema,
                                        instrucao: "Resuma preservando os fatos essenciais.",
                                        limite: limite, saida: min(ContextoModelo.saida, espaco))
            if ContextoModelo.tokens(texto) > espaco {
                texto = String(texto.prefix(espaco * 3))
            }
        }
        guard let recentes = ContextoModelo.podar(sistema: sistema, nota: texto, historico: historico,
                                                   pergunta: instrucao, limite: limite) else {
            throw InstrucaoLonga()
        }
        return try await gerar(ContextoModelo.prompt(nota: texto, historico: recentes, pergunta: instrucao),
                               sistema: sistema, saida: ContextoModelo.saida)
    }

    private func processar(
        _ texto: String, sistema: String, instrucao: String, limite: Int,
        saida: Int = ContextoModelo.saida
    ) async throws -> String {
        let mapear = "Aplique a instrução a este trecho da nota e preserve os detalhes relevantes.\n\(instrucao)"
        let juntar = "Combine os resultados parciais em ordem, elimine repetições e siga a instrução original.\n\(instrucao)"
        let limiteTexto = limite - ContextoModelo.tokens(sistema) - max(
            ContextoModelo.tokens(ContextoModelo.prompt(nota: "", pergunta: mapear)),
            ContextoModelo.tokens(ContextoModelo.prompt(nota: "", pergunta: juntar))
        ) - 1
        guard limiteTexto >= 4 else { throw InstrucaoLonga() }
        if ContextoModelo.tokens(texto) <= limiteTexto {
            return try await gerar(ContextoModelo.prompt(nota: texto, pergunta: instrucao),
                                   sistema: sistema, saida: saida)
        }

        var parciais: [String] = []
        for parte in ContextoModelo.partes(texto, limite: limiteTexto) {
            let prompt = ContextoModelo.prompt(nota: parte, pergunta: mapear)
            parciais.append(try await gerar(prompt, sistema: sistema, saida: ContextoModelo.saida))
        }
        return try await ContextoModelo.reduzir(parciais, limite: limiteTexto) { texto, maximo in
            let prompt = ContextoModelo.prompt(nota: texto, pergunta: juntar)
            return try await gerar(prompt, sistema: sistema, saida: min(maximo, saida))
        }
    }

    private func gerar(_ prompt: String, sistema: String, saida: Int) async throws -> String {
        let sessao = LanguageModelSession(instructions: sistema)
        var opcoes = GenerationOptions()
        opcoes.maximumResponseTokens = saida
        return try await sessao.respond(to: prompt, options: opcoes).content
    }

    private struct InstrucaoLonga: LocalizedError {
        var errorDescription: String? { "A instrução é longa demais para o modelo da Apple." }
    }
}
#endif

@MainActor
func modeloDisponivel() -> (any ModeloLocal)? {
    #if canImport(FoundationModels)
    if #available(iOS 26, macOS 26, *), SystemLanguageModel.default.isAvailable {
        return ModeloApple()
    }
    #endif
    return nil
}
