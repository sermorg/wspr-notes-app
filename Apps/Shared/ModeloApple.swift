import Foundation
import WsprCore

#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26, macOS 26, *)
struct ModeloApple: ModeloLocal {
    func responder(ao prompt: String) async throws -> String {
        let sessao = LanguageModelSession()
        return try await sessao.respond(to: prompt).content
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

    // TODO: implementar ModeloLocal com MLX e pesos locais para aparelhos sem Apple Intelligence.
    return nil
}
