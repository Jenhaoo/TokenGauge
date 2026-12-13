import SwiftUI
import UIKit

enum Theme {
    /// 品牌强调色，与 Assets 中的 AccentColor 一致。
    static let brandTint = Color(red: 0.91, green: 0.36, blue: 0.40)

    static func providerTint(_ provider: ProviderID) -> Color {
        switch provider {
        case .claude: Color(red: 0.91, green: 0.42, blue: 0.32)
        case .codex: Color(red: 0.10, green: 0.62, blue: 0.58)
        case .gemini: Color(red: 0.85, green: 0.60, blue: 0.16)
        case .deepseek: Color(red: 0.25, green: 0.38, blue: 0.94)
        case .deepinfra: Color(red: 0.09, green: 0.50, blue: 0.86)
        case .openrouter: Color(red: 0.44, green: 0.32, blue: 0.94)
        case .kimi: Color(red: 0.20, green: 0.52, blue: 0.88)
        case .zai: Color(red: 0.26, green: 0.48, blue: 0.96)
        case .alibaba: Color(red: 0.95, green: 0.42, blue: 0.06)
        case .opencodeGo: Color(red: 0.46, green: 0.30, blue: 1.0)
        case .newapi: Color(red: 0.78, green: 0.28, blue: 0.68)
        case .custom: Color(red: 0.30, green: 0.56, blue: 0.62)
        }
    }

    static func providerGradient(_ provider: ProviderID) -> LinearGradient {
        let tint = providerTint(provider)
        return LinearGradient(
            colors: [tint, tint.opacity(0.62)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static func urgencyColor(_ usedPercent: Double?) -> Color {
        guard let usedPercent else { return .secondary }
        if usedPercent >= 85 { return .red }
        if usedPercent >= 60 { return .orange }
        return .green
    }

    static func urgencyText(_ usedPercent: Double?) -> String {
        guard let usedPercent else { return "—" }
        if usedPercent >= 100 { return String(localized: "已超额") }
        if usedPercent >= 85 { return String(localized: "接近上限") }
        if usedPercent >= 60 { return String(localized: "注意用量") }
        return String(localized: "余量充足")
    }

    static let cardCornerRadius: CGFloat = 20

    static let muted = Color(uiColor: .secondaryLabel)
}

struct CardBackground: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.05), lineWidth: 1)
            )
    }
}

extension View {
    func tokenCard(padding: CGFloat = 16) -> some View {
        modifier(CardBackground(padding: padding))
    }
}
