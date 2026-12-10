import Foundation
import Observation
import WsprCore

#if canImport(WhisperKit)
@preconcurrency import WhisperKit

@MainActor
@Observable
final class WhisperLocal: Transcritor {
    enum Estado: Equatable {
        case inicial, baixando(Double), preparando, pronto, falhou
    }

    private(set) var estado = Estado.inicial
    private var motor: WhisperKit?

    func preparar(em pasta: URL) async {
        guard estado == .inicial || estado == .falhou else { return }
        estado = .preparando
        let marcador = pasta.appending(path: "modelo-local.txt")
        do {
            let modelo: URL
            if let caminho = try? String(contentsOf: marcador, encoding: .utf8),
               FileManager.default.fileExists(atPath: pasta.appending(path: caminho).path) {
                modelo = pasta.appending(path: caminho)
            } else {
                try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
                estado = .baixando(0)
                modelo = try await WhisperKit.download(
                    variant: "openai_whisper-base", downloadBase: pasta
                ) { @Sendable [weak self] progresso in
                    let fracao = progresso.fractionCompleted
                    Task { @MainActor in
                        guard let self, case .baixando(let anterior) = self.estado else { return }
                        self.estado = .baixando(max(anterior, fracao))
                    }
                }
            }

            estado = .preparando
            let motor = try await WhisperKit(WhisperKitConfig(
                modelFolder: modelo.path, tokenizerFolder: pasta,
                verbose: false, prewarm: false, load: true, download: false
            ))
            let caminho = String(modelo.path.dropFirst(pasta.path.count + 1))
            try caminho.write(to: marcador, atomically: true, encoding: .utf8)
            self.motor = motor
            estado = .pronto
        } catch {
            try? FileManager.default.removeItem(at: marcador)
            estado = .falhou
        }
    }

    func transcrever(_ arquivo: URL, idioma: String) async throws -> String {
        guard let motor else { throw TranscritorApple.Erro.idiomaIndisponivel }
        let lingua = Locale(identifier: idioma).language.languageCode?.identifier ?? "pt"
        let opcoes = DecodingOptions(language: lingua, skipSpecialTokens: true)
        let resultados: [TranscriptionResult] = try await motor.transcribe(
            audioPath: arquivo.path, decodeOptions: opcoes
        )
        let texto = resultados.map(\.text).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !texto.isEmpty else { throw ErroNota.textoVazio }
        return texto
    }
}
#endif
