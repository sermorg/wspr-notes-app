#if canImport(AppKit) && canImport(Carbon)
import AppKit
import Carbon
import SwiftUI
import WsprCore

@main
struct WsprNotesMac: App {
    @NSApplicationDelegateAdaptor(CentralMac.self) private var central

    var body: some Scene {
        Settings { EmptyView() }
    }
}

@MainActor
final class CentralMac: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let app = AppModel()
    private let estado = EstadoPainel()
    private var painel: PainelNotch?
    private var biblioteca: NSWindow?
    private var adesivos: [UUID: NSPanel] = [:]
    private var itemBarra: NSStatusItem?
    private var atalho: EventHotKeyRef?
    private var handler: EventHandlerRef?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let painel = PainelNotch(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        painel.delegate = self
        painel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
        painel.isOpaque = false
        painel.backgroundColor = .clear
        painel.hasShadow = false
        painel.hidesOnDeactivate = false
        painel.isMovable = false
        painel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let conteudo = AreaNotch(rootView: ConteudoNotch(app: app, estado: estado) { [weak self] in
            self?.abrirBiblioteca()
        })
        conteudo.sizingOptions = []
        conteudo.entrou = { [weak self] in self?.expandir(true) }
        conteudo.saiu = { [weak self] in
            guard let self, !estado.fixado, painelSemFoco,
                  self.painel?.frame.contains(NSEvent.mouseLocation) == false else { return }
            expandir(false)
        }
        painel.contentView = conteudo
        self.painel = painel
        posicionar(na: telaDoPonteiro)
        painel.orderFrontRegardless()
        criarMenu()
        registrarAtalho()
        app.mostrarAdesivo = { [weak self] id in self?.abrirAdesivo(id) }
        app.ativar()
        for nota in app.notas where nota.estaFixada { abrirAdesivo(nota.id, restaurando: true) }
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) { posicionar() }
    func applicationDidBecomeActive(_ notification: Notification) { app.ativar() }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { app.envio.receberRetorno(url) }
    }

    func windowDidResignKey(_ notification: Notification) {
        guard let painel, (notification.object as? NSWindow) === painel,
              !estado.fixado, !painel.frame.contains(NSEvent.mouseLocation) else { return }
        expandir(false)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let id = adesivos.first(where: { $0.value === sender })?.key else { return true }
        return app.fixar(false, em: id)
    }

    func windowWillClose(_ notification: Notification) {
        guard let janela = notification.object as? NSPanel,
              let id = adesivos.first(where: { $0.value === janela })?.key else { return }
        adesivos[id] = nil
    }

    private func abrirAdesivo(_ id: UUID, restaurando: Bool = false) {
        if let janela = adesivos[id] {
            NSApp.activate()
            janela.makeKeyAndOrderFront(nil)
            return
        }
        let nomeFrame = "Adesivo-\(id.uuidString)"
        let chaveTopo = "\(nomeFrame)-NoTopo"
        let janela = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 290, height: 240),
            styleMask: [.titled, .closable, .resizable, .utilityWindow],
            backing: .buffered, defer: false
        )
        janela.title = "Nota adesiva"
        janela.delegate = self
        janela.isReleasedWhenClosed = false
        janela.hidesOnDeactivate = false
        janela.isMovableByWindowBackground = true
        janela.contentMinSize = NSSize(width: 210, height: 150)
        janela.center()
        janela.setFrameUsingName(nomeFrame)
        janela.setFrameAutosaveName(nomeFrame)
        let noTopo = UserDefaults.standard.bool(forKey: chaveTopo)
        janela.level = noTopo ? .floating : .normal
        let conteudo = NSHostingView(rootView: AdesivoMac(app: app, id: id, noTopo: noTopo) { [weak janela] valor in
            janela?.level = valor ? .floating : .normal
            UserDefaults.standard.set(valor, forKey: chaveTopo)
        })
        conteudo.sizingOptions = []
        janela.contentView = conteudo
        adesivos[id] = janela
        if restaurando {
            janela.orderFrontRegardless()
        } else {
            NSApp.activate()
            janela.makeKeyAndOrderFront(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let atalho { UnregisterEventHotKey(atalho) }
        if let handler { RemoveEventHandler(handler) }
    }

    private var painelSemFoco: Bool { painel?.isKeyWindow != true }

    private var telaDoPonteiro: NSScreen? {
        NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
    }

    private func posicionar(na telaEscolhida: NSScreen? = nil, expandido: Bool? = nil) {
        guard let painel,
              let tela = telaEscolhida ?? painel.screen ?? telaDoPonteiro ?? NSScreen.main else { return }
        let frame = tela.frame
        var centro = frame.midX
        var topo = tela.visibleFrame.maxY
        var larguraPilula: CGFloat = 150
        let recorte = tela.safeAreaInsets.top
        if recorte > 0 {
            topo = frame.maxY - recorte
            if let esquerda = tela.auxiliaryTopLeftArea, let direita = tela.auxiliaryTopRightArea,
               direita.minX > esquerda.maxX {
                centro = (esquerda.maxX + direita.minX) / 2
                larguraPilula = direita.minX - esquerda.maxX
            }
        }
        estado.larguraPilula = larguraPilula
        estado.larguraPainel = max(larguraPilula, min(340, frame.width - 32))
        let aberto = expandido ?? estado.expandido
        let largura = aberto ? estado.larguraPainel : estado.larguraPilula
        let altura = aberto ? EstadoPainel.alturaPainel : EstadoPainel.alturaPilula
        painel.setFrame(NSRect(x: centro - largura / 2, y: topo - altura,
                               width: largura, height: altura), display: true)
    }

    private func expandir(_ expandir: Bool) {
        guard estado.expandido != expandir else { return }
        if expandir {
            app.ativar()
            posicionar(expandido: true)
        }
        estado.reduzirMovimento = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let animacao: Animation = estado.reduzirMovimento
            ? .easeInOut(duration: 0.18)
            : .spring(duration: 0.35, bounce: 0)
        withAnimation(animacao, completionCriteria: .removed) {
            estado.expandido = expandir
        } completion: { [weak self] in
            guard let self, !expandir, !estado.expandido else { return }
            posicionar()
        }
        if !expandir, painel?.isKeyWindow == true { painel?.resignKey() }
    }

    @objc private func alternarPainel() {
        if estado.fixado {
            estado.fixado = false
            expandir(false)
        } else {
            estado.fixado = true
            posicionar(na: telaDoPonteiro)
            expandir(true)
        }
    }

    @objc private func abrirBiblioteca() {
        estado.fixado = false
        expandir(false)
        if biblioteca == nil {
            let janela = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 640, height: 570),
                styleMask: [.titled, .closable, .miniaturizable, .resizable],
                backing: .buffered, defer: false
            )
            janela.title = Tema.nome
            janela.isReleasedWhenClosed = false
            janela.minSize = NSSize(width: 440, height: 400)
            janela.contentView = NSHostingView(rootView: Conteudo(app: app))
            janela.center()
            biblioteca = janela
        }
        NSApp.activate()
        biblioteca?.makeKeyAndOrderFront(nil)
    }

    private func criarMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: Tema.icone, accessibilityDescription: Tema.nome)
        let menu = NSMenu()
        let abrir = NSMenuItem(title: "Abrir painel", action: #selector(alternarPainel), keyEquivalent: "")
        abrir.target = self
        menu.addItem(abrir)
        let notas = NSMenuItem(title: "Todas as notas", action: #selector(abrirBiblioteca), keyEquivalent: "")
        notas.target = self
        menu.addItem(notas)
        menu.addItem(.separator())
        let sair = NSMenuItem(title: "Sair do Wspr Notes", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        sair.target = NSApp
        menu.addItem(sair)
        item.menu = menu
        itemBarra = item
    }

    private func registrarAtalho() {
        var tipo = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let id = EventHotKeyID(signature: 0x57535052, id: 1)
        let alvo = GetApplicationEventTarget()
        let contexto = Unmanaged.passUnretained(self).toOpaque()
        let instalacao = InstallEventHandler(alvo, { _, _, contexto in
            guard let contexto else { return OSStatus(eventNotHandledErr) }
            let central = Unmanaged<CentralMac>.fromOpaque(contexto).takeUnretainedValue()
            Task { @MainActor in central.alternarPainel() }
            return noErr
        }, 1, &tipo, contexto, &handler)
        if instalacao == noErr {
            estado.atalhoDisponivel = RegisterEventHotKey(
                UInt32(kVK_Space), UInt32(optionKey), id, alvo, 0, &atalho
            ) == noErr
        }
    }
}

private struct AdesivoMac: View {
    let app: AppModel
    let id: UUID
    @State var noTopo: Bool
    let mudarNivel: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Sempre no topo", isOn: $noTopo)
                .onChange(of: noTopo) { _, valor in mudarNivel(valor) }
            ScrollView {
                Text(app.notas.first(where: { $0.id == id })?.texto ?? "")
                    .font(.system(.body, design: .serif))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 1, green: 0.96, blue: 0.83))
        .environment(\.colorScheme, .light)
        .alertaLocal(app)
    }
}

private final class PainelNotch: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class AreaNotch: NSHostingView<ConteudoNotch> {
    var entrou: (() -> Void)?
    var saiu: (() -> Void)?
    private var area: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let nova = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(nova)
        area = nova
    }

    override func mouseEntered(with event: NSEvent) { entrou?() }
    override func mouseExited(with event: NSEvent) { saiu?() }
}

@MainActor
@Observable
private final class EstadoPainel {
    static let alturaPilula: CGFloat = 32
    static let alturaPainel: CGFloat = alturaPilula + 340
    var expandido = false
    var fixado = false
    var larguraPilula: CGFloat = 150
    var larguraPainel: CGFloat = 340
    var reduzirMovimento = false
    var atalhoDisponivel = false
}

private struct ConteudoNotch: View {
    let app: AppModel
    let estado: EstadoPainel
    let abrirBiblioteca: () -> Void
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        ZStack(alignment: .top) {
            pilula
                .id(estado.reduzirMovimento && estado.expandido)
                .transition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .tint(Tema.tinta(esquema))
    }

    private var pilula: some View {
        VStack(spacing: 0) {
            HStack {
                Sussurro(gravando: app.inicioGravacao != nil, sobrePapelClaro: true)
                    .frame(width: 40, height: 16)
                    .padding(.horizontal, 7)
                    .background(Tema.papel(.light), in: Capsule())
                if estado.expandido {
                    Text(Tema.nome).font(.caption.weight(.medium)).foregroundStyle(.white)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: EstadoPainel.alturaPilula)
            .background(Tema.notch)

            if estado.expandido {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        BotaoGravar(app: app)
                        if estado.atalhoDisponivel {
                            Text("⌥ Espaço").font(.caption).foregroundStyle(.secondary)
                                .help("Abrir ou fechar o painel")
                        }
                        Spacer()
                        Button("Todas as notas", action: abrirBiblioteca)
                    }
                    EstadoLocal(app: app)
                    if let mensagem = app.mensagem {
                        HStack {
                            Text(mensagem).font(.callout)
                            Button("OK") { app.mensagem = nil }
                        }
                    }
                    Divider()
                    ScrollView {
                        if let nota = app.notas.first {
                            DetalheNota(app: app, id: nota.id, tituloInstrucao: "Peça algo pra nota")
                                .id(nota.id)
                        } else {
                            Text("Nenhuma nota por aqui.")
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(14)
                .frame(height: EstadoPainel.alturaPainel - EstadoPainel.alturaPilula)
                .background(Tema.papel(esquema))
                .transition(.opacity)
            }
        }
        .frame(width: estado.expandido ? estado.larguraPainel : estado.larguraPilula,
               height: estado.expandido ? EstadoPainel.alturaPainel : EstadoPainel.alturaPilula,
               alignment: .top)
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 16, bottomTrailingRadius: 16))
    }
}
#endif
