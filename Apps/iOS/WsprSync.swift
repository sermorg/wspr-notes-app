import SwiftUI
import UIKit
import WatchConnectivity
import WsprCore

@main
struct WsprSync: App {
    @UIApplicationDelegateAdaptor(PonteWatch.self) private var ponte
    @Environment(\.scenePhase) private var fase

    var body: some Scene {
        WindowGroup {
            Conteudo(app: ponte.app)
                .onChange(of: fase) { _, fase in
                    if fase == .active { ponte.ativar() }
                }
        }
    }
}

@MainActor
final class PonteWatch: NSObject, UIApplicationDelegate, WCSessionDelegate {
    let app = AppModel()
    private var importando = false
    private var importarNovamente = false

    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
        ativar()
        return true
    }

    func ativar() {
        app.ativar()
        importarDoWatch()
    }

    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?
    ) {
        if activationState == .activated { Task { @MainActor in importarDoWatch() } }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }

    nonisolated func session(_ session: WCSession, didReceive file: WCSessionFile) {
        guard let valor = file.metadata?["id"] as? String, let id = UUID(uuidString: valor) else { return }
        // O sistema remove a URL temporária ao retornar deste callback.
        do {
            let entrada = try Fila.pastaPadrao().appendingPathComponent("Watch", isDirectory: true)
            try FileManager.default.createDirectory(at: entrada, withIntermediateDirectories: true)
            let arquivo = entrada.appendingPathComponent(id.uuidString).appendingPathExtension("m4a")
            do {
                try FileManager.default.moveItem(at: file.fileURL, to: arquivo)
            } catch let erro as CocoaError where erro.code == .fileWriteFileExists {
                // Uma entrega anterior está pendente de importação.
            }
            Task { @MainActor in ativar() }
        } catch {
            let mensagem = error.localizedDescription
            Task { @MainActor in app.mensagem = mensagem }
        }
    }

    private func importarDoWatch() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        if importando {
            importarNovamente = true
            return
        }
        importando = true
        Task {
            defer { importando = false }
            repeat {
                importarNovamente = false
                do {
                    let pasta = try Fila.pastaPadrao()
                    let entrada = pasta.appendingPathComponent("Watch", isDirectory: true)
                    try FileManager.default.createDirectory(at: entrada, withIntermediateDirectories: true)
                    let arquivos = try FileManager.default.contentsOfDirectory(
                        at: entrada, includingPropertiesForKeys: [.contentModificationDate]
                    )
                    for origem in arquivos {
                        guard let id = UUID(uuidString: origem.deletingPathExtension().lastPathComponent) else { continue }
                        do {
                            if await !app.jaEnfileirado(id) {
                                let arquivo = pasta.appendingPathComponent(origem.lastPathComponent)
                                if !FileManager.default.fileExists(atPath: arquivo.path) {
                                    try FileManager.default.copyItem(at: origem, to: arquivo)
                                }
                                let data = try origem.resourceValues(forKeys: [.contentModificationDate])
                                    .contentModificationDate ?? .now
                                try await app.enfileirar(arquivo, id: id, data: data)
                            }
                            let conectado = app.online != false
                            WCSession.default.transferUserInfo(["id": id.uuidString, "online": conectado])
                            try FileManager.default.removeItem(at: origem)
                        } catch {
                            app.mensagem = error.localizedDescription
                        }
                    }
                } catch {
                    app.mensagem = error.localizedDescription
                }
            } while importarNovamente
        }
    }
}
