import SwiftUI

@main
struct WsprSyncMac: App {
    @State private var app = AppModel()
    @Environment(\.scenePhase) private var fase

    var body: some Scene {
        WindowGroup {
            Conteudo(app: app)
                .frame(minWidth: 460, minHeight: 480)
                .onChange(of: fase, initial: true) { _, fase in
                    if fase == .active { app.ativar() }
                }
        }
    }
}
