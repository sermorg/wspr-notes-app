import Foundation

@MainActor
public protocol Transcritor {
    func transcrever(_ arquivo: URL, idioma: String) async throws -> String
}

// TODO: oferecer WhisperKit como outra implementação de Transcritor.
#if canImport(Speech) && !os(watchOS)
@preconcurrency import Speech

public struct TranscritorApple: Transcritor {
    public enum Erro: LocalizedError {
        case idiomaIndisponivel, permissao, vazio, tempoEsgotado
        public var errorDescription: String? {
            switch self {
            case .idiomaIndisponivel: "Transcrição no aparelho indisponível nesse idioma"
            case .permissao: "Autorize o reconhecimento de fala nos ajustes do sistema."
            case .vazio: "Nenhuma fala foi reconhecida."
            case .tempoEsgotado: "A transcrição demorou demais. Tente de novo."
            }
        }
    }

    public init() {}

    public func transcrever(_ arquivo: URL, idioma: String) async throws -> String {
        let autorizado = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { @Sendable status in
                continuation.resume(returning: status == .authorized)
            }
        }
        guard autorizado else { throw Erro.permissao }
        guard let reconhecedor = SFSpeechRecognizer(locale: Locale(identifier: idioma)),
              reconhecedor.supportsOnDeviceRecognition else {
            throw Erro.idiomaIndisponivel
        }
        let pedido = SFSpeechURLRecognitionRequest(url: arquivo)
        pedido.requiresOnDeviceRecognition = true
        pedido.shouldReportPartialResults = false
        let (stream, respostas) = AsyncThrowingStream<String, Error>.makeStream()
        let tarefa = reconhecedor.recognitionTask(with: pedido) { @Sendable resultado, erro in
            if let resultado, resultado.isFinal {
                respostas.yield(resultado.bestTranscription.formattedString)
                respostas.finish()
            } else if let erro {
                respostas.finish(throwing: erro)
            }
        }
        let limite = Task {
            try await Task.sleep(for: .seconds(120))
            respostas.finish(throwing: Erro.tempoEsgotado)
        }
        defer {
            limite.cancel()
            tarefa.cancel()
        }
        for try await texto in stream where !texto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return texto
        }
        throw Erro.vazio
    }
}
#endif
