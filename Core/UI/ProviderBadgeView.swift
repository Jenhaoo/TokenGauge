import SwiftUI

struct ProviderBadgeView: View {
    let provider: ProviderID
    var size: CGFloat = 36

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(Theme.providerGradient(provider))
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: provider.symbolName)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .accessibilityHidden(true)
    }
}
