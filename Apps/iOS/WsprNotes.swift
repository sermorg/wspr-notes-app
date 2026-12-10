import SwiftUI

@main
struct WsprNotes: App {
    @State private var app = AppModel()
    @Environment(\.scenePhase) private var fase

    var body: some Scene {
        WindowGroup {
            Conteudo(app: app)
                .onOpenURL { app.envio.receberRetorno($0) }
                .onChange(of: fase, initial: true) { _, fase in
                    if fase == .active { app.ativar() }
                }
        }
    }
}
