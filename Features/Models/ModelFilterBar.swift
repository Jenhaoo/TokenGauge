import SwiftUI

struct ModelFilterBar: View {
    @Binding var searchText: String
    let providers: [ProviderID]
    @Binding var selectedProvider: ProviderID?
    let resultCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextField(String(localized: "搜索模型名称或 ID"), text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .accessibilityIdentifier("model-search-field")
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "清除搜索"))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip(title: String(localized: "全部"), provider: nil)
                    ForEach(providers) { provider in
                        chip(title: provider.shortName, provider: provider)
                    }
                }
                .padding(.vertical, 1)
            }

            HStack(spacing: 6) {
                Text(String(localized: "\(resultCount) 个模型"))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .accessibilityIdentifier("model-result-count")
                if let selectedProvider {
                    Text("·")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Text(selectedProvider.displayName)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
            }
        }
    }

    private func chip(title: String, provider: ProviderID?) -> some View {
        let selected = selectedProvider == provider
        return Button {
            selectedProvider = provider
        } label: {
            HStack(spacing: 5) {
                if let provider {
                    ProviderBadgeView(provider: provider, size: 16)
                }
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(selected ? Color.white : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(chipColor(provider, selected: selected)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(provider.map { "model-filter-\($0.rawValue)" } ?? "model-filter-all")
    }

    private func chipColor(_ provider: ProviderID?, selected: Bool) -> Color {
        guard selected else { return Color.primary.opacity(0.06) }
        guard let provider else { return .accentColor }
        return Theme.providerTint(provider)
    }
}
