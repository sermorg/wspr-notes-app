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
    private var ordemAdesivos: [UUID] = []
    private var cicloAtalho: Task<Void, Never>?
    private var segurandoAtalho = false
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
        painel.becomesKeyOnlyIfNeeded = true
        let conteudo = AreaNotch(rootView: ConteudoNotch(app: app, estado: estado,
            abrirBiblioteca: { [weak self] in self?.abrirBiblioteca() },
            fixar: { [weak self] id, ponto in self?.fixarAdesivo(id, em: ponto) },
            mostrarPainel: { [weak self] in self?.expandir(true) }
        ))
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

    func windowDidBecomeKey(_ notification: Notification) {
        guard let id = adesivos.first(where: { $0.value === (notification.object as? NSWindow) })?.key else { return }
        UserDefaults.standard.set(true, forKey: "AdesivoLido.\(id)")
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let id = adesivos.first(where: { $0.value === sender })?.key else { return true }
        return app.fixar(false, em: id)
    }

    func windowWillClose(_ notification: Notification) {
        guard let janela = notification.object as? NSPanel,
              let id = adesivos.first(where: { $0.value === janela })?.key else { return }
        adesivos[id] = nil
        ordemAdesivos.removeAll { $0 == id }
    }

    private func fixarAdesivo(_ id: UUID, em ponto: NSPoint?) {
        if app.fixar(true, em: id) { abrirAdesivo(id, em: ponto) }
    }

    private func abrirAdesivo(_ id: UUID, restaurando: Bool = false, em ponto: NSPoint? = nil) {
        if let janela = adesivos[id] {
            NSApp.activate()
            janela.makeKeyAndOrderFront(nil)
            return
        }
        let medida: CGFloat = 264
        let origem = painel?.frame ?? .zero
        let tela = painel?.screen ?? telaDoPonteiro ?? NSScreen.main
        let area = tela?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        let ordem = ordemAdesivos.count
        let leque: [CGFloat] = [0, -32, 32, -60, 60]
        let deslocamento = leque[ordem % leque.count]
        let base = ponto ?? NSPoint(x: origem.midX + 180 + deslocamento, y: origem.maxY - 68 - abs(deslocamento) / 4)
        let destino = NSRect(
            x: min(max(area.minX, base.x - medida / 2), area.maxX - medida),
            y: min(max(area.minY, base.y - medida), area.maxY - medida),
            width: medida, height: medida
        )
        let janela = PainelNotch(contentRect: destino, styleMask: [.borderless], backing: .buffered, defer: false)
        janela.title = "Nota adesiva"
        janela.delegate = self
        janela.isReleasedWhenClosed = false
        janela.hidesOnDeactivate = false
        janela.isMovableByWindowBackground = true
        janela.level = .floating
        janela.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        janela.isOpaque = false
        janela.backgroundColor = .clear
        janela.hasShadow = false
        let inclinacao = deslocamento == 0 ? 0 : deslocamento.sign == .minus ? -5.0 : 5.0
        let conteudo = NSHostingView(rootView: AdesivoMac(
            app: app, id: id, inclinacao: inclinacao,
            janelaEmFoco: { [weak janela] in janela?.isKeyWindow == true },
            fechar: { [weak self, weak janela] in
                if let self, let janela, self.windowShouldClose(janela) { janela.close() }
            }
        ))
        conteudo.sizingOptions = []
        janela.contentView = conteudo
        let nomeFrame = "WsprAdesivo.\(id)"
        if restaurando { janela.setFrameUsingName(nomeFrame) }
        janela.setFrameAutosaveName(nomeFrame)
        adesivos[id] = janela
        ordemAdesivos.append(id)
        janela.orderFrontRegardless()

        guard !restaurando, ponto == nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        janela.setFrameOrigin(NSPoint(x: origem.midX - medida / 2, y: origem.maxY - medida))
        Task { @MainActor [weak janela] in
            let inicio = Date.now
            while let janela, janela.isVisible {
                let t = min(Date.now.timeIntervalSince(inicio) / 0.54, 1)
                let mola = t == 1 ? 1 : 1 - exp(-7 * t) * cos(10 * t)
                janela.setFrameOrigin(NSPoint(
                    x: origem.midX - medida / 2 + (destino.minX - origem.midX + medida / 2) * mola,
                    y: origem.maxY - medida + (destino.minY - origem.maxY + medida) * mola
                ))
                if t == 1 { break }
                try? await Task.sleep(for: .milliseconds(16))
            }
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
        estado.temRecorte = recorte > 0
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
            painel?.makeKeyAndOrderFront(nil)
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
        let simbolo = NSImage(named: "NotchSimbolo")
        simbolo?.size = NSSize(width: 18, height: 6)
        simbolo?.accessibilityDescription = Tema.nome
        item.button?.image = simbolo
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
        var tipos = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let id = EventHotKeyID(signature: 0x57535052, id: 1)
        let alvo = GetApplicationEventTarget()
        let contexto = Unmanaged.passUnretained(self).toOpaque()
        let instalacao = InstallEventHandler(alvo, { _, evento, contexto in
            guard let evento, let contexto else { return OSStatus(eventNotHandledErr) }
            let central = Unmanaged<CentralMac>.fromOpaque(contexto).takeUnretainedValue()
            let apertou = GetEventKind(evento) == UInt32(kEventHotKeyPressed)
            Task { @MainActor in central.tratarAtalho(apertou) }
            return noErr
        }, 2, &tipos, contexto, &handler)
        if instalacao == noErr {
            estado.atalhoDisponivel = RegisterEventHotKey(
                UInt32(kVK_Space), UInt32(optionKey), id, alvo, 0, &atalho
            ) == noErr
        }
    }
    private func tratarAtalho(_ apertou: Bool) {
        if apertou {
            guard !segurandoAtalho, !app.ocupado, !app.temAudioPendente else { return }
            segurandoAtalho = true
            posicionar(na: telaDoPonteiro)
            cicloAtalho = Task { await app.gravarOuParar() }
        } else if segurandoAtalho {
            segurandoAtalho = false
            let inicio = cicloAtalho
            cicloAtalho = Task {
                await inicio?.value
                if app.inicioGravacao != nil, app.notaDaInstrucao == nil { await app.gravarOuParar() }
            }
        }
    }
}

private struct AdesivoMac: View {
    let app: AppModel
    let id: UUID
    let inclinacao: Double
    let janelaEmFoco: () -> Bool
    let fechar: () -> Void
    @Environment(\.colorScheme) private var esquema
    @FocusState private var foco: Bool
    @State private var hover = false
    @State private var janelaAtiva = false
    @State private var pedirIA = false
    @State private var confirmarEnvio = false
    @AppStorage private var lida: Bool

    init(app: AppModel, id: UUID, inclinacao: Double, janelaEmFoco: @escaping () -> Bool,
         fechar: @escaping () -> Void) {
        self.app = app
        self.id = id
        self.inclinacao = inclinacao
        self.janelaEmFoco = janelaEmFoco
        self.fechar = fechar
        _lida = AppStorage(wrappedValue: false, "AdesivoLido.\(id)")
    }

    var body: some View {
        if let nota = app.notas.first(where: { $0.id == id }) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SussurroNotch()
                    if !lida {
                        Circle().fill(.secondary).frame(width: 4, height: 4)
                            .accessibilityLabel("Nota nova")
                    }
                    Spacer()
                    Text(nota.criadaEm, format: .dateTime.hour().minute())
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Text(PayloadNota(nota: nota).titulo)
                    .tituloWspr(.title2).lineLimit(2)
                ScrollView {
                    Text(nota.texto).font(.system(size: 13))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                EstadoEnvioNota(app: app, nota: nota)
                if hover || foco || janelaAtiva || pedirIA || confirmarEnvio {
                    HStack(spacing: 5) {
                        acao("Copiar", icone: "document.on.document") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(nota.texto, forType: .string)
                        }
                        acao("Enviar pro agente", icone: "paperplane") { confirmarEnvio = true }
                            .disabled(!app.envio.configurado || app.envio.emEnvio.contains(id))
                        acao("Pedir pra IA", icone: "sparkles") { pedirIA = true }
                            .disabled(!app.podeIterar)
                        Spacer()
                        acao("Fechar", icone: "xmark", executar: fechar)
                    }
                } else {
                    Color.clear.frame(height: 22).accessibilityHidden(true)
                }
            }
            .padding(14)
            .frame(width: 240, height: 240)
            .background(esquema == .dark ? Color(white: 0.09) :
                        Color(red: 247/255, green: 246/255, blue: 242/255),
                        in: RoundedRectangle(cornerRadius: 8))
            .shadow(color: .black.opacity(0.16), radius: 5, y: 2)
            .rotationEffect(.degrees(janelaAtiva ? 0 : inclinacao))
            .frame(width: 264, height: 264)
            .onHover { hover = $0 }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
                janelaAtiva = janelaEmFoco()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
                janelaAtiva = janelaEmFoco()
            }
            .focusable()
            .focused($foco)
            .onChange(of: foco) { _, focou in if focou { lida = true } }
            .simultaneousGesture(TapGesture().onEnded { lida = true })
            .confirmationDialog("Enviar para \(app.envio.destino.nome)?", isPresented: $confirmarEnvio) {
                Button("Enviar") { Task { await app.envio.enviar(nota, manual: true) } }
            }
            .popover(isPresented: $pedirIA) {
                DetalheNota(app: app, id: id, tituloInstrucao: "Peça algo pra nota")
                    .editor.padding(16).frame(width: 310)
            }
            .alertaLocal(app)
        }
    }

    private func acao(_ titulo: String, icone: String, executar: @escaping () -> Void) -> some View {
        Button(action: executar) { Image(systemName: icone).frame(width: 15, height: 15) }
            .accessibilityLabel(titulo)
            .help(titulo)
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
    var temRecorte = false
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
    let fixar: (UUID, NSPoint?) -> Void
    let mostrarPainel: () -> Void
    @State private var ajustes = false
    @State private var notaRecente: UUID?
    @State private var mostrarConfirmacao = false
    @FocusState private var focoPilula: Bool
    @Environment(\.colorScheme) private var esquema

    var body: some View {
        ZStack(alignment: .top) {
            pilula
                .id(estado.reduzirMovimento && estado.expandido)
                .transition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .tint(Tema.tinta(esquema))
        .onChange(of: app.ultimaNotaSalva) { _, id in
            notaRecente = id
            mostrarConfirmacao = id != nil
        }
        .onChange(of: app.envio.erros) { _, erros in
            if let notaRecente, erros[notaRecente.uuidString] != nil { mostrarPainel() }
        }
        .onChange(of: app.mensagem) { _, mensagem in
            if mensagem != nil { mostrarPainel() }
        }
        .onChange(of: app.envio.confirmacoes) { _, confirmacoes in
            if let notaRecente, confirmacoes[notaRecente.uuidString] != nil {
                mostrarConfirmacao = true
            }
        }
        .onChange(of: transcrevendo) { _, ativo in
            if ativo { AccessibilityNotification.Announcement("Transcrevendo").post() }
        }
        .task(id: avisoPilula) {
            guard mostrarConfirmacao else { return }
            AccessibilityNotification.Announcement(avisoPilula).post()
            do {
                try await Task.sleep(for: .seconds(2))
                mostrarConfirmacao = false
            } catch {}
        }
    }

    private var avisoPilula: String {
        guard mostrarConfirmacao, let notaRecente else { return "" }
        return app.envio.confirmacoes[notaRecente.uuidString] ?? "Nota salva"
    }

    private var transcrevendo: Bool { app.transcrevendo }

    private var valorAcessivel: Text {
        if let inicio = app.inicioGravacao { return Text(inicio, style: .timer) }
        return Text(transcrevendo ? "Transcrevendo" : avisoPilula)
    }

    private var cabecalho: some View {
        Button {
            Task { await app.gravarOuParar(instrucaoPara: app.notaDaInstrucao) }
        } label: {
            HStack(spacing: 6) {
                if !avisoPilula.isEmpty && !app.ocupado {
                    Label(avisoPilula, systemImage: "checkmark").lineLimit(1)
                } else {
                    SussurroNotch(ativo: app.inicioGravacao != nil || transcrevendo)
                    if let inicio = app.inicioGravacao {
                        Text(inicio, style: .timer).monospacedDigit()
                    } else if transcrevendo {
                        Text("Transcrevendo")
                    } else if estado.expandido || focoPilula {
                        Text(estado.atalhoDisponivel ? "Segure ⌥ Espaço pra falar" : "Clique pra gravar")
                    }
                }
            }
            .font(.caption)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: EstadoPainel.alturaPilula)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($focoPilula)
        .accessibilityLabel(app.inicioGravacao == nil ? "Gravar nota" : "Parar gravação")
        .accessibilityValue(valorAcessivel)
        .accessibilityAddTraits(app.inicioGravacao == nil ? [] : .updatesFrequently)
        .disabled(!app.armazenamentoPronto || (app.inicioGravacao == nil && (app.ocupado || app.temAudioPendente)))
        .background(Tema.notch)
        .opacity(estado.temRecorte && !estado.expandido && !app.ocupado &&
                 avisoPilula.isEmpty && !focoPilula ? 0.001 : 1)
    }

    private var pilula: some View {
        VStack(spacing: 0) {
            cabecalho

            if estado.expandido {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Últimas notas").tituloWspr(.title2)
                    EstadoLocal(app: app)
                    if let mensagem = app.mensagem {
                        HStack {
                            Text(mensagem).font(.callout)
                            Button("OK") { app.mensagem = nil }
                        }
                    }
                    Divider()
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(app.notas.prefix(3)) { nota in
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(PayloadNota(nota: nota).titulo).lineLimit(1)
                                        Spacer()
                                        Text(nota.criadaEm, format: .dateTime.hour().minute())
                                            .foregroundStyle(.secondary)
                                    }
                                    Text(nota.texto).foregroundStyle(.secondary).lineLimit(1)
                                    EstadoEnvioNota(app: app, nota: nota)
                                }
                                .font(.caption)
                                .contentShape(Rectangle())
                                .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { gesto in
                                    if hypot(gesto.translation.width, gesto.translation.height) >= 32 {
                                        fixar(nota.id, NSEvent.mouseLocation)
                                    }
                                })
                                .contextMenu {
                                    Button("Fixar na tela") { fixar(nota.id, nil) }
                                }
                            }
                            if let nota = app.notas.first, app.podeIterar || app.notaDaInstrucao == nota.id {
                                DetalheNota(app: app, id: nota.id, tituloInstrucao: "Peça algo pra última nota")
                                    .editor.id(nota.id)
                            } else {
                                Text(app.notas.isEmpty ? "Nenhuma nota ainda" : "Só transcrição")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    HStack {
                        Button("Fixar na tela") {
                            if let nota = app.notas.first { fixar(nota.id, nil) }
                        }
                        .disabled(app.notas.isEmpty)
                        Button("Ajustes") { ajustes = true }
                        Spacer()
                        Button("Sair") { NSApp.terminate(nil) }
                    }
                    .buttonStyle(.bordered)
                    .sheet(isPresented: $ajustes) {
                        @Bindable var app = app
                        AjustesEnvio(envio: app.envio, modeloGrande: $app.modeloGrande)
                    }
                    Button("Todas as notas", action: abrirBiblioteca).buttonStyle(.link)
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
