import SwiftUI

enum SharkyTheme {
    static let background = Color(hex: 0x08090B)
    static let surface = Color(hex: 0x121418)
    static let elevated = Color(hex: 0x1A1E24)
    static let line = Color(hex: 0x292E36)
    static let primary = Color(hex: 0xF4F6F8)
    static let secondary = Color(hex: 0x929AA6)
    static let accent = Color(hex: 0x83A9FF)
    static let mint = Color(hex: 0x7CE0BD)
    static let warning = Color(hex: 0xF2C879)
    static let quick = Animation.spring(response: 0.26, dampingFraction: 0.82)
    static let soft = Animation.spring(response: 0.58, dampingFraction: 0.88)
    static let small: CGFloat = 12
    static let medium: CGFloat = 18
    static let large: CGFloat = 26
}

private extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: 1)
    }
}

struct SharkyPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(SharkyTheme.quick, value: configuration.isPressed)
    }
}
