import Foundation
import Observation
import WsprCore

#if canImport(AVFoundation) && canImport(Speech)
@MainActor
@Observable
final class AppModel {
    private struct AudioPendente {
        let url: URL
        let notaID: UUID?
        let data: Date
    }

    private(set) var notas: [Nota] = []
    private(set) var inicioGravacao: Date?
    private(set) var notaDaInstrucao: UUID?
    private(set) var atividade: String?
    private(set) var podeIterar = false
    private(set) var armazenamentoPronto = false
    private var pendente: AudioPendente?
    private var arquivo: ArquivoNotas?
    var mensagem: String?

    let whisper = WhisperLocal()
    private let gravador = Gravador()
    private let apple = TranscritorApple()
    private var pasta: URL?

    var temAudioPendente: Bool { pendente != nil }
    var ocupado: Bool { atividade != nil || inicioGravacao != nil }

    func ativar() {
        podeIterar = modeloDisponivel() != nil
        if !armazenamentoPronto {
            do {
                var pasta = try FileManager.default.url(
                    for: .applicationSupportDirectory, in: .userDomainMask,
                    appropriateFor: nil, create: true
                ).appending(path: "Wspr Notes", directoryHint: .isDirectory)
                try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
                var valores = URLResourceValues()
                valores.isExcludedFromBackup = true
                try pasta.setResourceValues(valores)
                let arquivo = ArquivoNotas(url: pasta.appending(path: "notas.json"))
                notas = try arquivo.carregar()
                self.arquivo = arquivo
                self.pasta = pasta
                armazenamentoPronto = true
            } catch {
                mensagem = "Não foi possível abrir as notas locais. \(error.localizedDescription)"
            }
        }
        if let pasta, whisper.estado == .inicial { prepararWhisper(em: pasta) }
    }

    func tentarBaixarModelo() {
        if let pasta { prepararWhisper(em: pasta) }
    }

    private func prepararWhisper(em pasta: URL) {
        Task { await whisper.preparar(em: pasta.appending(path: "Whisper", directoryHint: .isDirectory)) }
    }

    func gravarOuParar(instrucaoPara id: UUID? = nil) async {
        if inicioGravacao != nil {
            guard id == notaDaInstrucao else { return }
            await parar()
            return
        }
        guard armazenamentoPronto, !ocupado, pendente == nil else { return }
        if id != nil, modeloDisponivel() == nil { podeIterar = false; return }

        atividade = "Abrindo microfone…"
        defer { atividade = nil }
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).m4a")
        do {
            try await gravador.iniciar(em: url)
            notaDaInstrucao = id
            inicioGravacao = .now
        } catch {
            try? FileManager.default.removeItem(at: url)
            mensagem = error.localizedDescription
        }
    }

    private func parar() async {
        guard let inicioGravacao else { return }
        defer {
            self.inicioGravacao = nil
            notaDaInstrucao = nil
        }
        do {
            let (url, _) = try gravador.parar()
            pendente = AudioPendente(url: url, notaID: notaDaInstrucao, data: inicioGravacao)
            self.inicioGravacao = nil
            await transcreverPendente()
        } catch {
            mensagem = error.localizedDescription
        }
    }

    func transcreverPendente() async {
        guard !ocupado, let pendente else { return }
        atividade = "Transcrevendo…"
        defer { atividade = nil }
        do {
            let transcritor: any Transcritor = whisper.estado == .pronto ? whisper : apple
            let texto = try await transcritor.transcrever(pendente.url, idioma: "pt-BR")
            if let id = pendente.notaID {
                try await aplicar(texto, em: id)
            } else {
                try salvar([Nota(transcricao: texto, criadaEm: pendente.data)] + notas)
            }
            limparAudioPendente()
        } catch {
            mensagem = error.localizedDescription
        }
    }

    func descartarAudioPendente() {
        guard !ocupado else { return }
        limparAudioPendente()
    }

    private func limparAudioPendente() {
        if let pendente { try? FileManager.default.removeItem(at: pendente.url) }
        pendente = nil
    }

    func editar(_ instrucao: String, em id: UUID) async {
        guard !ocupado else { return }
        atividade = "Atualizando nota…"
        defer { atividade = nil }
        do { try await aplicar(instrucao, em: id) }
        catch { mensagem = error.localizedDescription }
    }

    private func aplicar(_ instrucao: String, em id: UUID) async throws {
        guard let indice = notas.firstIndex(where: { $0.id == id }) else { return }
        guard let modelo = modeloDisponivel() else {
            podeIterar = false
            throw ModeloIndisponivel()
        }
        var atualizadas = notas
        atividade = "Atualizando nota…"
        atualizadas[indice] = try await notas[indice].aplicando(instrucao, com: modelo)
        try salvar(atualizadas)
    }

    func desfazer(em id: UUID) {
        guard !ocupado, let indice = notas.firstIndex(where: { $0.id == id }) else { return }
        var atualizadas = notas
        atualizadas[indice].desfazer()
        do { try salvar(atualizadas) }
        catch { mensagem = error.localizedDescription }
    }

    private func salvar(_ atualizadas: [Nota]) throws {
        guard let arquivo else { throw CocoaError(.fileWriteUnknown) }
        try arquivo.salvar(atualizadas)
        notas = atualizadas
    }

    private struct ModeloIndisponivel: LocalizedError {
        var errorDescription: String? { "Editar a nota precisa de Apple Intelligence." }
    }
}
#endif
