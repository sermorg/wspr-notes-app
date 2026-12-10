import Foundation
import Observation
import WsprCore
#if os(iOS)
import ActivityKit
import WidgetKit
#endif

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
    private(set) var transcrevendo = false
    private(set) var ultimaNotaSalva: UUID?
    private(set) var modeloLocalDisponivel = false
    var modeloGrande = UserDefaults.standard.bool(forKey: ModeloRemoto.preferencia) {
        didSet { UserDefaults.standard.set(modeloGrande, forKey: ModeloRemoto.preferencia) }
    }
    var podeIterar: Bool { modeloGrande || modeloLocalDisponivel }
    private(set) var armazenamentoPronto = false
    private var pendente: AudioPendente?
    private var arquivo: ArquivoNotas?
    var mensagem: String?
    let envio = EnvioNotas()
    #if os(macOS)
    var mostrarAdesivo: ((UUID) -> Void)?
    #endif

    #if os(iOS)
    private var atualizarAtividade: Task<Void, Never>?
    #endif

    let whisper = WhisperLocal()
    private let gravador = Gravador()
    private let apple = TranscritorApple()
    private var pasta: URL?

    var temAudioPendente: Bool { pendente != nil }
    var ocupado: Bool { atividade != nil || inicioGravacao != nil }

    func ativar() {
        modeloLocalDisponivel = modeloDisponivel() != nil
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
                #if os(iOS)
                atualizarWidget()
                sincronizarAtividade()
                #endif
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
        if id != nil, !modeloGrande, modeloDisponivel() == nil { modeloLocalDisponivel = false; return }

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

    func importarAudio(_ origem: URL) async {
        guard armazenamentoPronto, !ocupado, pendente == nil else { return }
        let acessou = origem.startAccessingSecurityScopedResource()
        defer { if acessou { origem.stopAccessingSecurityScopedResource() } }
        let url = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString)
            .appendingPathExtension(origem.pathExtension)
        do {
            try FileManager.default.copyItem(at: origem, to: url)
            pendente = AudioPendente(url: url, notaID: nil, data: .now)
            await transcreverPendente()
        } catch {
            try? FileManager.default.removeItem(at: url)
            mensagem = "Não foi possível abrir o áudio. \(error.localizedDescription)"
        }
    }

    func transcreverPendente() async {
        guard !ocupado, let pendente else { return }
        transcrevendo = true
        #if os(iOS)
        atividade = "Transcrevendo no aparelho"
        #else
        atividade = "Transcrevendo"
        #endif
        defer {
            atividade = nil
            transcrevendo = false
        }
        do {
            let transcritor: any Transcritor = whisper.estado == .pronto ? whisper : apple
            let texto = try await transcritor.transcrever(pendente.url, idioma: "pt-BR")
            if let id = pendente.notaID {
                try await aplicar(texto, em: id)
                limparAudioPendente()
            } else {
                let nota = try Nota(transcricao: texto, criadaEm: pendente.data)
                try salvar([nota] + notas)
                ultimaNotaSalva = nota.id
                limparAudioPendente()
                if envio.ativo {
                    Task {
                        await envio.enviar(nota)
                    }
                }
            }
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
        let remoto = modeloGrande ? ModeloRemoto() : nil
        guard let modelo: any ModeloLocal = (remoto as (any ModeloLocal)?) ?? modeloDisponivel() else {
            modeloLocalDisponivel = false
            throw ModeloIndisponivel()
        }
        atividade = "Atualizando nota…"
        var editada = try await notas[indice].aplicando(instrucao, com: modelo)
        var atualizadas = notas
        editada.fixar(atualizadas[indice].estaFixada)
        atualizadas[indice] = editada
        try salvar(atualizadas)
        if remoto?.usouModeloLocal == true { mensagem = "Modelo grande indisponível. Usei o modelo da Apple." }
    }

    func desfazer(em id: UUID) {
        guard !ocupado, let indice = notas.firstIndex(where: { $0.id == id }) else { return }
        var atualizadas = notas
        atualizadas[indice].desfazer()
        do { try salvar(atualizadas) }
        catch { mensagem = error.localizedDescription }
    }

    @discardableResult
    func fixar(_ fixada: Bool, em id: UUID) -> Bool {
        guard let indice = notas.firstIndex(where: { $0.id == id }) else { return false }
        var atualizadas = notas
        #if os(iOS)
        if fixada {
            for outro in atualizadas.indices where outro != indice {
                atualizadas[outro].fixar(false)
            }
        }
        #endif
        atualizadas[indice].fixar(fixada)
        do {
            try salvar(atualizadas)
            #if os(iOS)
            if fixada { sincronizarAtividade(iniciar: true) }
            #endif
            return true
        } catch {
            mensagem = error.localizedDescription
            return false
        }
    }

    private func salvar(_ atualizadas: [Nota]) throws {
        guard let arquivo else { throw CocoaError(.fileWriteUnknown) }
        try arquivo.salvar(atualizadas)
        notas = atualizadas
        #if os(iOS)
        atualizarWidget()
        sincronizarAtividade()
        #endif
    }

    #if os(iOS)
    private func sincronizarAtividade(iniciar: Bool = false) {
        let anterior = atualizarAtividade
        atualizarAtividade = Task {
            await anterior?.value
            let fixada = notas.first(where: \.estaFixada)
            for atividade in Activity<NotaFixada>.activities where atividade.attributes.id != fixada?.id {
                await atividade.end(nil, dismissalPolicy: .immediate)
            }
            guard let fixada else { return }
            let titulo = PayloadNota(nota: fixada).titulo
            let estado = NotaFixada.ContentState(titulo: titulo, trecho: String(fixada.texto.prefix(160)))
            let conteudo = ActivityContent(state: estado, staleDate: nil)
            if let atividade = Activity<NotaFixada>.activities.first(where: { $0.attributes.id == fixada.id }) {
                if atividade.content.state != estado { await atividade.update(conteudo) }
            } else if iniciar && ActivityAuthorizationInfo().areActivitiesEnabled {
                _ = try? Activity.request(attributes: NotaFixada(id: fixada.id),
                                          content: conteudo, pushType: nil)
            }
        }
    }

    private func atualizarWidget() {
        do {
            guard let pasta = FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier: "group.io.polpa.wsprnotes"
            ) else { throw CocoaError(.fileWriteNoPermission) }
            var url = pasta.appending(path: "adesivo.json")
            let arquivo = ArquivoNotas(url: url)
            if let ultima = notas.first {
                try arquivo.salvar([ultima])
                var valores = URLResourceValues()
                valores.isExcludedFromBackup = true
                try url.setResourceValues(valores)
            } else {
                guard FileManager.default.fileExists(atPath: arquivo.url.path) else { return }
                try FileManager.default.removeItem(at: arquivo.url)
            }
            WidgetCenter.shared.reloadTimelines(ofKind: "WsprNotesWidget")
        } catch {
            mensagem = "Não foi possível atualizar o widget. \(error.localizedDescription)"
        }
    }
    #endif

    private struct ModeloIndisponivel: LocalizedError {
        var errorDescription: String? { "Editar a nota precisa de Apple Intelligence." }
    }
}
#endif
