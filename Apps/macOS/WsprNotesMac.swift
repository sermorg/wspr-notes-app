#if canImport(AppKit) && canImport(Carbon)
import AppKit
import Carbon
import SwiftUI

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
            guard let self, !estado.fixado, painelSemFoco else { return }
            expandir(false)
        }
        painel.contentView = conteudo
        self.painel = painel
        posicionar()
        painel.orderFrontRegardless()
        criarMenu()
        registrarAtalho()
        app.ativar()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) { posicionar() }
    func applicationDidBecomeActive(_ notification: Notification) { app.ativar() }

    func windowDidResignKey(_ notification: Notification) {
        guard let painel, (notification.object as? NSWindow) === painel,
              !estado.fixado, !painel.frame.contains(NSEvent.mouseLocation) else { return }
        expandir(false)
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let atalho { UnregisterEventHotKey(atalho) }
        if let handler { RemoveEventHandler(handler) }
    }

    private var painelSemFoco: Bool { painel?.isKeyWindow != true }

    private func posicionar() {
        // NSScreen.main acompanha a janela em foco. A primeira tela contém a barra principal.
        guard let tela = NSScreen.screens.first, let painel else { return }
        let frame = tela.frame
        let temNotch = tela.safeAreaInsets.top > 0
        let alturaBarra = temNotch ? tela.safeAreaInsets.top + 19 : 28
        let larguraNotch: CGFloat
        if let esquerda = tela.auxiliaryTopLeftArea, let direita = tela.auxiliaryTopRightArea {
            larguraNotch = max(150, direita.minX - esquerda.maxX)
        } else {
            larguraNotch = 150
        }
        estado.alturaBarra = alturaBarra
        estado.recorte = temNotch ? tela.safeAreaInsets.top : 0
        let largura = estado.expandido ? 400 : larguraNotch
        let altura = estado.expandido ? alturaBarra + 340 : alturaBarra
        let topo = temNotch ? frame.maxY : frame.maxY - 3
        painel.setFrame(NSRect(x: frame.midX - largura / 2, y: topo - altura,
                               width: largura, height: altura), display: true)
    }

    private func expandir(_ expandir: Bool) {
        guard estado.expandido != expandir else { return }
        if expandir { app.ativar() }
        estado.expandido = expandir
        posicionar()
        if !expandir, painel?.isKeyWindow == true { painel?.resignKey() }
    }

    @objc private func alternarPainel() {
        if estado.fixado {
            estado.fixado = false
            expandir(false)
        } else {
            estado.fixado = true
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
    var expandido = false
    var fixado = false
    var recorte: CGFloat = 0
    var alturaBarra: CGFloat = 28
    var atalhoDisponivel = false
}

private struct ConteudoNotch: View {
    let app: AppModel
    let estado: EstadoPainel
    let abrirBiblioteca: () -> Void
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: Tema.icone)
                    .foregroundStyle(app.inicioGravacao == nil ? .white : Tema.gravando)
                if estado.recorte == 0 || estado.expandido {
                    Text(Tema.nome).font(.caption.weight(.medium)).foregroundStyle(.white)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, estado.recorte)
            .frame(height: estado.alturaBarra)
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
                            DetalheNota(app: app, id: nota.id).id(nota.id)
                        } else {
                            Text("Nenhuma nota por aqui.")
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(14)
                .background(Tema.papel(esquema))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: estado.expandido ? 18 : 12))
        .tint(Tema.tinta(esquema))
    }
}
#endif
