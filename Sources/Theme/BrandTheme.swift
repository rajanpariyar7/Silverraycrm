import SwiftUI

enum BrandTheme {
    static let windowBg = Color(hex: 0xF3FAFA)
    static let surface = Color(hex: 0xFFFFFF)
    static let tealPrimary = Color(hex: 0x0D9488)
    static let tealDeep = Color(hex: 0x0F766E)
    static let tealMuted = Color(hex: 0x8EC9C5)
    static let aquaPill = Color(hex: 0xB8F3F0)
    static let aquaLight = Color(hex: 0xE6F8F7)
    static let mintBorder = Color(hex: 0xD6E6E6)
    static let slateInk = Color(hex: 0x0F172A)
    static let slateMid = Color(hex: 0x334155)
    static let slateMuted = Color(hex: 0x64748B)
    static let emeraldAccent = Color(hex: 0x047857)
    static let successContainer = Color(hex: 0xECFDF5)
    static let errorCrimson = Color(hex: 0xB91C1C)
    static let errorContainer = Color(hex: 0xFEF2F2)

    static var backdropGradient: LinearGradient {
        LinearGradient(
            colors: [windowBg, Color(hex: 0xF9FDFD), surface],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

struct BrandCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(BrandTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(BrandTheme.mintBorder, lineWidth: 1)
            )
    }
}

extension View {
    func brandCard() -> some View {
        modifier(BrandCardModifier())
    }
}
