import SwiftUI

enum Theme {
    static let ground = dynamic(light: 0xFFFFFF, dark: 0x121314)
    static let card = dynamic(light: 0xECEBE7, dark: 0x202224)
    static let ink = dynamic(light: 0x17181A, dark: 0xF3F2EE)
    static let quiet = dynamic(light: 0x5D6065, dark: 0xA9ACB1)
    static let delete = dynamic(light: 0xD42B1E, dark: 0xE5402F)
    static let keep = dynamic(light: 0x137A4B, dark: 0x1D9A61)

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat(hex >> 16 & 0xFF) / 255,
                green: CGFloat(hex >> 8 & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1)
        })
    }
}

/// Grand bouton plein, pour l'action principale d'un écran.
struct FilledButton: ButtonStyle {
    var color: Color = Theme.ink
    var text: Color = Theme.ground
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(text)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(color, in: .rect(cornerRadius: 16))
            .opacity(!isEnabled ? 0.4 : configuration.isPressed ? 0.8 : 1)
    }
}
