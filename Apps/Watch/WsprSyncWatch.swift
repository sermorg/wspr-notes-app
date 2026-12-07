import SwiftUI
import WatchConnectivity
import WatchKit
import WsprCore

@main
struct WsprSyncWatch: App {
    @State private var watch = GravacaoWatch()
    @Environment(\.scenePhase) private var fase

    var body: some Scene {
        WindowGroup {
            VStack(spacing: 10) {
                if watch.gravando {
                    Button("Parar") { watch.parar() }
                } else if watch.mandado {
                    Text("Mandado ✓")
                } else {
                    Button("Gravar") { Task { await watch.gravar() } }
                        .disabled(watch.iniciando)
                    if let aviso = watch.aviso {
                        Text(aviso).font(.caption).multilineTextAlignment(.center)
                    } else if watch.temPendencia {
                        Text("Aguardando o iPhone").font(.caption)
                    }
                }
            }
            .tint(.white)
            .onChange(of: fase, initial: true) { _, fase in
                if fase == .active { watch.ativar() }
            }
        }
    }
}

@MainActor
@Observable
final class GravacaoWatch: NSObject, WCSessionDelegate {
    private let gravador = Gravador()
    private var arquivoGravando: URL?
    private var confirmacao: Task<Void, Never>?
    private var reenvio: Task<Void, Never>?
    private(set) var iniciando = false
    private(set) var mandado = false
    private(set) var temPendencia = false
    private(set) var aviso: String?

    var gravando: Bool { arquivoGravando != nil }

    func ativar() {
        guard WCSession.isSupported() else {
            aviso = "Use um Apple Watch emparelhado com o iPhone."
            return
        }
        WCSession.default.delegate = self
        if WCSession.default.activationState == .activated {
            transferirPendentes()
        } else {
            WCSession.default.activate()
        }
    }

    private func pasta() throws -> URL {
        let pasta = try Fila.pastaPadrao()
        try FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        return pasta
    }

    func gravar() async {
        guard !iniciando, !gravando else { return }
        aviso = nil
        iniciando = true
        defer { iniciando = false }
        do {
            let temporaria = try pasta().appendingPathComponent("Gravando", isDirectory: true)
            try FileManager.default.createDirectory(at: temporaria, withIntermediateDirectories: true)
            let arquivo = temporaria.appendingPathComponent(UUID().uuidString).appendingPathExtension("m4a")
            try await gravador.iniciar(em: arquivo)
            arquivoGravando = arquivo
        } catch {
            aviso = error.localizedDescription
        }
    }

    func parar() {
        guard let origem = arquivoGravando else { return }
        arquivoGravando = nil
        do {
            _ = try gravador.parar()
            let arquivo = try pasta().appendingPathComponent(origem.lastPathComponent)
            try FileManager.default.moveItem(at: origem, to: arquivo)
            transferirPendentes()
        } catch {
            aviso = error.localizedDescription
        }
    }

    private func transferirPendentes() {
        do {
            let arquivos = try FileManager.default.contentsOfDirectory(at: pasta(), includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "m4a" }
            temPendencia = !arquivos.isEmpty
            guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }

            let sessao = WCSession.default
            let agora = Date.now
            let emTransito = Set(sessao.outstandingFileTransfers.compactMap { $0.file.metadata?["id"] as? String })
            for arquivo in arquivos {
                let id = arquivo.deletingPathExtension().lastPathComponent
                guard !emTransito.contains(id) else { continue }
                let ultimaTentativa = UserDefaults.standard.object(forKey: id) as? Date ?? .distantPast
                guard agora.timeIntervalSince(ultimaTentativa) >= 30 else { continue }
                UserDefaults.standard.set(agora, forKey: id)
                sessao.transferFile(arquivo, metadata: ["id": id])
            }
            if temPendencia, reenvio == nil {
                reenvio = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(30))
                    guard let self, !Task.isCancelled else { return }
                    self.reenvio = nil
                    self.transferirPendentes()
                }
            }
        } catch {
            aviso = error.localizedDescription
        }
    }

    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?
    ) {
        let mensagem = error?.localizedDescription
        Task { @MainActor in
            if let mensagem { aviso = mensagem }
            if activationState == .activated { transferirPendentes() }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any]) {
        guard let valor = userInfo["id"] as? String, let id = UUID(uuidString: valor),
              let online = userInfo["online"] as? Bool else { return }
        Task { @MainActor in confirmar(id, online: online) }
    }

    private func confirmar(_ id: UUID, online: Bool) {
        do {
            let arquivo = try pasta().appendingPathComponent(id.uuidString).appendingPathExtension("m4a")
            guard FileManager.default.fileExists(atPath: arquivo.path) else { return }
            try FileManager.default.removeItem(at: arquivo)
            UserDefaults.standard.removeObject(forKey: id.uuidString)
            transferirPendentes()
            aviso = online ? nil : "Vou mandar quando voltar a internet"
            guard online else { return }
            WKInterfaceDevice.current().play(.click)
            confirmacao?.cancel()
            mandado = true
            confirmacao = Task {
                try? await Task.sleep(for: .seconds(2))
                if !Task.isCancelled { mandado = false }
            }
        } catch {
            aviso = error.localizedDescription
        }
    }
}
