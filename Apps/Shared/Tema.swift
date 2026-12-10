import SwiftUI

enum Tema {
    static let nome = "Wspr Notes"
    // Ícone da interface. O ícone instalado fica em Assets.xcassets/AppIcon.
    static let icone = "waveform"
    static let notch = Color(white: 18.0 / 255)
    static let gravando = Color(red: 1, green: 106.0 / 255, blue: 61.0 / 255)
    static let divisoria = Color(white: 0.5).opacity(0.25)

    static func papel(_ esquema: ColorScheme) -> Color {
        esquema == .dark
            ? Color(red: 28.0 / 255, green: 28.0 / 255, blue: 26.0 / 255)
            : Color(red: 247.0 / 255, green: 247.0 / 255, blue: 242.0 / 255)
    }

    static func tinta(_ esquema: ColorScheme) -> Color {
        esquema == .dark
            ? Color(red: 252.0 / 255, green: 252.0 / 255, blue: 248.0 / 255)
            : Color(white: 41.0 / 255)
    }
}

struct BotaoPilula: ButtonStyle {
    @Environment(\.colorScheme) private var esquema
    @Environment(\.isEnabled) private var habilitado

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(Tema.tinta(esquema), in: Capsule())
            .foregroundStyle(Tema.papel(esquema))
            .opacity(!habilitado ? 0.45 : configuration.isPressed ? 0.75 : 1)
    }
}
