import SwiftUI

// Colours come from here only, so the whole look can be restyled in one place.
// Trimmed from napkin-quest's Theme (same Paint idea, none of its game-specific tokens).

struct Paint: Equatable, Sendable {
    var red: Double, green: Double, blue: Double, alpha: Double

    init(_ hex: UInt32, alpha: Double = 1) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
        self.alpha = alpha
    }

    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }
}

struct Theme: Equatable, Sendable {
    var ink = Paint(0xF2F5FF)
    var inkDim = Paint(0xA9B4E8)
    var background = Paint(0x0A0D33)
    var fieldTop = Paint(0x141A5C)
    var fieldBottom = Paint(0x0B0F3A)
    var panel = Paint(0x1C2570, alpha: 0.9)
    var border = Paint(0xE6ECFF, alpha: 0.7)
    var accent = Paint(0xFFD24A)
    var onAccent = Paint(0x2A1B00)
    var positive = Paint(0x5BE38A)
    var danger = Paint(0xFF4D5E)
    var ball = Paint(0xFFFFFF)
    var ramp = Paint(0x5BE38A)
    var obstacle = Paint(0xFF8A3D)
    var bumper = Paint(0xE46BFF)
    var bucket = Paint(0x4DE1FF)

    static let neon = Theme()
}

private struct ThemeKey: EnvironmentKey { static let defaultValue = Theme.neon }
extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

struct ChunkyButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .heavy, design: .rounded))
            .foregroundStyle(prominent ? theme.onAccent.color : theme.ink.color)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(prominent ? theme.accent.color : theme.panel.color, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(theme.border.color, lineWidth: 2))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
