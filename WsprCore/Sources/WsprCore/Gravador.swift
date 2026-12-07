#if canImport(AVFoundation)
import AVFoundation

@MainActor
public final class Gravador {
    public enum Erro: LocalizedError {
        case permissao, inicio, semAudio
        public var errorDescription: String? {
            switch self {
            case .permissao: "Autorize o microfone nos ajustes do sistema."
            case .inicio: "Não foi possível começar a gravação."
            case .semAudio: "A gravação não contém áudio."
            }
        }
    }

    private var gravador: AVAudioRecorder?
    public init() {}

    public func iniciar(em arquivo: URL) async throws {
        #if os(macOS)
        let permitido = await AVCaptureDevice.requestAccess(for: .audio)
        #elseif os(watchOS)
        let permitido = await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { @Sendable permitido in
                continuation.resume(returning: permitido)
            }
        }
        #else
        let permitido = await AVAudioApplication.requestRecordPermission()
        #endif
        guard permitido else { throw Erro.permissao }
        #if !os(macOS)
        let sessao = AVAudioSession.sharedInstance()
        try sessao.setCategory(.record, mode: .default)
        try sessao.setActive(true)
        #endif
        do {
            let gravador = try AVAudioRecorder(url: arquivo, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ])
            guard gravador.record() else { throw Erro.inicio }
            self.gravador = gravador
        } catch {
            desativarSessao()
            throw error
        }
    }

    public func parar() throws -> (arquivo: URL, duracao: TimeInterval) {
        guard let gravador else { throw Erro.semAudio }
        let duracao = gravador.currentTime
        gravador.stop()
        self.gravador = nil
        desativarSessao()
        guard duracao > 0 else {
            try? FileManager.default.removeItem(at: gravador.url)
            throw Erro.semAudio
        }
        return (gravador.url, duracao)
    }

    private func desativarSessao() {
        #if !os(macOS)
        try? AVAudioSession.sharedInstance().setActive(false)
        #endif
    }
}
#endif
