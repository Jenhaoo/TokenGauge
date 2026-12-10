import SwiftUI

struct ModelRowView: View {
    let model: ModelInfo

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(model.displayName)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if model.isFree {
                        tag(String(localized: "免费"), color: .green)
                    }
                    if model.isReasoning {
                        tag(String(localized: "推理"), color: .purple)
                    }
                }

                Text(model.modelID)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if model.contextText != nil || model.pricing?.summary != nil {
                    HStack(spacing: 10) {
                        if let context = model.contextText {
                            Label(context, systemImage: "text.alignleft")
                        }
                        if let price = model.pricing?.summary {
                            Text(price)
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }
            }

            Spacer(minLength: 4)

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }

    private func tag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Capsule().fill(color.opacity(0.12)))
    }
}
