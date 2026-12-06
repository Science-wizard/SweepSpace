import SwiftUI

enum Theme {
    static let background = LinearGradient(
        colors: [Color(hex: 0x0A0A12), Color(hex: 0x12121F), Color(hex: 0x090910)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let accent = Color(hex: 0x7C8CF8)
    static let accentAlt = Color(hex: 0x4FD1C5)
    static let warning = Color(hex: 0xFFB86B)
    static let danger = Color(hex: 0xFF6B81)
    static let positive = Color(hex: 0x6EE7A8)

    static let textPrimary = Color.white.opacity(0.94)
    static let textSecondary = Color.white.opacity(0.58)
    static let textTertiary = Color.white.opacity(0.38)

    static let cardFill = Color.white.opacity(0.045)
    static let cardStroke = Color.white.opacity(0.075)
    static let chipFill = Color.white.opacity(0.07)

    static let ringTrack = Color.white.opacity(0.07)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension View {
    func cardSurface(cornerRadius: CGFloat = 18) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Theme.cardFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Theme.cardStroke)
            )
    }
}
