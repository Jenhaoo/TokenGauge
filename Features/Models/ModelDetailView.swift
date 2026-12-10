import SwiftUI
import UIKit

struct ModelDetailView: View {
    @Environment(\.dismiss) private var dismiss

    let account: Account
    let model: ModelInfo

    @State private var showRawJSON = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if model.hasRichMetadata {
                        basicInfoSection
                        limitsSection
                        pricingSection
                        capabilitiesSection
                        modalitiesSection
                        if let usage = model.monthlyUsage, usage.hasValues {
                            monthlyUsageSection(usage)
                        }
                    } else {
                        infoCard
                    }
                    if let raw = model.rawJSON {
                        rawCard(raw)
                    }
                }
                .frame(maxWidth: 700, alignment: .leading)
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(String(localized: "模型详情"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "完成")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            ProviderBadgeView(provider: account.provider, size: 52)
            VStack(alignment: .leading, spacing: 5) {
                Text(model.displayName)
                    .font(.title3.bold())
                    .lineLimit(2)
                Text(model.modelID)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                HStack(spacing: 6) {
                    if model.isFree {
                        tag(String(localized: "免费"), color: .green)
                    }
                    if model.isReasoning {
                        tag(String(localized: "推理"), color: .purple)
                    }
                    tag(account.provider.shortName, color: Theme.providerTint(account.provider))
                    tag(account.name, color: Theme.muted)
                }
            }
            Spacer(minLength: 0)
        }
        .tokenCard()
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "模型信息"))
                .font(.headline)
            metaRow(String(localized: "供应商"), account.provider.displayName)
            metaRow(String(localized: "账号"), account.name)
            metaRow(String(localized: "模型 ID"), model.modelID, monospaced: true)
            metaRow(String(localized: "上下文长度"), model.contextLength.map(ModelInfo.tokenCount) ?? String(localized: "未提供"))
            metaRow(String(localized: "最大输出"), model.outputLimit.map(ModelInfo.tokenCount) ?? String(localized: "未提供"))
            metaRow(String(localized: "输入价格"), model.pricing?.inputText().map { "\($0) / 1M tokens" } ?? String(localized: "未提供"))
            metaRow(String(localized: "输出价格"), model.pricing?.outputText().map { "\($0) / 1M tokens" } ?? String(localized: "未提供"))
            if let createdAt = model.createdAt {
                metaRow(String(localized: "创建日期"), createdAt.formatted(.dateTime.year().month().day().hour().minute()))
            } else {
                metaRow(String(localized: "创建日期"), String(localized: "未提供"))
            }
            if let ownedBy = model.ownedBy {
                metaRow(String(localized: "归属"), ownedBy)
            }
            if let description = model.modelDescription, !description.isEmpty {
                metaRow(String(localized: "说明"), localizedModelDescription(description))
            }
        }
        .tokenCard()
    }

    // MARK: - 富元数据分区

    private var basicInfoSection: some View {
        section(String(localized: "基本信息")) {
            metaRow(String(localized: "供应商"), account.provider.displayName, labelWidth: 84)
            metaRow(String(localized: "账号"), account.name, labelWidth: 84)
            metaRow(String(localized: "模型 ID"), model.modelID, monospaced: true, labelWidth: 84)
            metaRow(String(localized: "规范 ID"), model.canonicalID ?? String(localized: "未提供"), monospaced: true, labelWidth: 84)
            metaRow(String(localized: "模型家族"), model.family ?? String(localized: "未提供"), labelWidth: 84)
            metaRow(String(localized: "知识截止"), model.knowledge ?? String(localized: "未提供"), labelWidth: 84)
            metaRow(String(localized: "发布日期"), model.releaseDate ?? String(localized: "未提供"), labelWidth: 84)
            metaRow(String(localized: "开源权重"), openWeightsText(model.openWeights), labelWidth: 84)
            if let description = model.modelDescription, !description.isEmpty {
                metaRow(String(localized: "说明"), localizedModelDescription(description), labelWidth: 84)
            }
        }
    }

    private var limitsSection: some View {
        section(String(localized: "限制")) {
            metaRow(String(localized: "上下文长度"), model.contextLength.map(ModelInfo.tokenCount) ?? String(localized: "未提供"), labelWidth: 84)
            metaRow(String(localized: "最大输出"), model.outputLimit.map(ModelInfo.tokenCount) ?? String(localized: "未提供"), labelWidth: 84)
        }
    }

    private var pricingSection: some View {
        section(String(localized: "价格")) {
            metaRow(String(localized: "输入"), priceText(model.pricing?.inputPerMillion), labelWidth: 84)
            metaRow(String(localized: "输出"), priceText(model.pricing?.outputPerMillion), labelWidth: 84)
            metaRow(String(localized: "缓存读"), priceText(model.cacheReadPricePerMillion), labelWidth: 84)
        }
    }

    private var capabilitiesSection: some View {
        section(String(localized: "能力")) {
            metaRow(String(localized: "推理"), model.isReasoning ? String(localized: "支持") : String(localized: "不支持"), labelWidth: 84)
            metaRow(String(localized: "推理档位"), listText(model.reasoningEfforts), labelWidth: 84)
            metaRow("tools", capabilityText(model.supportsTools), labelWidth: 84)
            metaRow(String(localized: "结构化输出"), capabilityText(model.supportsStructuredOutput), labelWidth: 84)
            metaRow("temperature", capabilityText(model.supportsTemperature), labelWidth: 84)
            metaRow("top_p", capabilityText(model.supportsTopP), labelWidth: 84)
            metaRow("top_k", capabilityText(model.supportsTopK), labelWidth: 84)
            metaRow(String(localized: "系统更新"), capabilityText(model.supportsSystemUpdates), labelWidth: 84)
            metaRow(String(localized: "档位更新"), capabilityText(model.supportsEffortUpdates), labelWidth: 84)
        }
    }

    private var modalitiesSection: some View {
        section(String(localized: "模态")) {
            metaRow(String(localized: "输入"), listText(model.inputModalities), labelWidth: 84)
            metaRow(String(localized: "输出"), listText(model.outputModalities), labelWidth: 84)
        }
    }

    private func monthlyUsageSection(_ usage: ModelMonthlyUsage) -> some View {
        section(String(localized: "套餐月额度")) {
            metaRow("go", usageValue(usage.go), labelWidth: 84)
            metaRow("go-plus", usageValue(usage.goPlus), labelWidth: 84)
            metaRow("go-teams", usageValue(usage.goTeams), labelWidth: 84)
        }
    }

    private func section<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
            content()
        }
        .tokenCard()
    }

    private func priceText(_ value: Double?) -> String {
        guard let value else { return String(localized: "未提供") }
        return (model.pricing?.currencySymbol ?? "$") + ModelPricing.number(value) + " / 1M tokens"
    }

    /// 接口返回的说明若是内置文案，允许按当前语言查表；其余文本原样显示。
    private func localizedModelDescription(_ text: String) -> String {
        String(localized: LocalizedStringResource(stringLiteral: text))
    }

    private func listText(_ values: [String]?) -> String {
        guard let values, !values.isEmpty else { return String(localized: "未提供") }
        return values.joined(separator: String(localized: "、"))
    }

    private func capabilityText(_ value: Bool?) -> String {
        guard let value else { return String(localized: "未提供") }
        return value ? String(localized: "支持") : String(localized: "不支持")
    }

    private func openWeightsText(_ value: Bool?) -> String {
        guard let value else { return String(localized: "未提供") }
        return value ? String(localized: "是") : String(localized: "否")
    }

    private func usageValue(_ value: Int?) -> String {
        value.map(String.init) ?? String(localized: "未提供")
    }

    private func rawCard(_ raw: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            DisclosureGroup(isExpanded: $showRawJSON) {
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(raw)
                        .font(.system(.caption2, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )
                .padding(.top, 8)
            } label: {
                HStack(spacing: 6) {
                    Text(String(localized: "原始返回字段"))
                        .font(.headline)
                    Spacer()
                    Text("JSON")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .tint(.secondary)
            .accessibilityIdentifier("model-raw-json")
        }
        .tokenCard()
    }

    private func metaRow(
        _ title: String,
        _ value: String,
        monospaced: Bool = false,
        labelWidth: CGFloat = 108
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title)
                .foregroundStyle(.secondary)
                .frame(width: labelWidth, alignment: .leading)
            Text(value)
                .font(monospaced ? .subheadline.monospaced() : .subheadline)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.subheadline)
    }

    private func tag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.12)))
    }
}
