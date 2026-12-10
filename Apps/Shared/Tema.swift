import SwiftUI

enum Tema {
    static let nome = "Wspr Notes"
    // Símbolo SF usado nos controles da biblioteca local.
    static let icone = "waveform"
    static let notch = Color.black
    static let gravando = Color(red: 1, green: 106.0 / 255, blue: 61.0 / 255)
    static let divisoria = Color(red: 71.0 / 255, green: 67.0 / 255, blue: 42.0 / 255).opacity(0.2)
    static let terciaria = Color(red: 172.0 / 255, green: 173.0 / 255, blue: 168.0 / 255)
    static let sobreBotao = Color(red: 252.0 / 255, green: 252.0 / 255, blue: 248.0 / 255)
    static let botao = Color(white: 41.0 / 255)

    static func secundaria(_ esquema: ColorScheme) -> Color {
        esquema == .dark ? terciaria : Color(red: 114.0 / 255, green: 114.0 / 255, blue: 110.0 / 255)
    }

    static func cartao(_ esquema: ColorScheme) -> Color {
        esquema == .dark ? botao : .white
    }

    static func papel(_ esquema: ColorScheme) -> Color {
        esquema == .dark
            ? Color(red: 28.0 / 255, green: 28.0 / 255, blue: 26.0 / 255)
            : Color(red: 247.0 / 255, green: 247.0 / 255, blue: 242.0 / 255)
    }

    static func tinta(_ esquema: ColorScheme) -> Color {
        esquema == .dark ? sobreBotao : botao
    }
}

struct BotaoPilula: ButtonStyle {
    @Environment(\.isEnabled) private var habilitado

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(Tema.botao, in: Capsule())
            .foregroundStyle(Tema.sobreBotao)
            .opacity(!habilitado ? 0.45 : configuration.isPressed ? 0.75 : 1)
    }
}


extension View {
    func tituloWspr(_ estilo: Font.TextStyle = .largeTitle) -> some View {
        font(.system(estilo, design: .serif).weight(.regular))
            .tracking(estilo == .largeTitle ? -1.2 : -0.4)
    }
}
