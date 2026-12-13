import SwiftUI
import UIKit

/// 账号的「使用趋势」页：窗口与时间范围切换、已用百分比曲线、耗尽预测。
struct HistoryView: View {
    let store: UsageStore
    let accountID: UUID

    @State private var selectedWindow: String?
    @State private var timeRange: HistoryTimeRange = .day
    @State private var samples: [QuotaSample] = []
    @State private var windowTitles: [String] = []

    private var account: Account? { store.account(withID: accountID) }
    private var snapshot: UsageSnapshot? { account.flatMap { store.snapshot(for: $0) } }
    private var rangeStart: Date { Date.now.addingTimeInterval(-timeRange.seconds) }

    var body: some View {
        Group {
            if account == nil {
                ContentUnavailableView(String(localized: "账号已删除"), systemImage: "person.crop.circle.badge.xmark")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if windowTitles.isEmpty {
                            emptyWindows
                        } else {
                            controls
                            chartCard
                            predictionCard
                        }
                    }
                    .frame(maxWidth: 700, alignment: .leading)
                    .padding(20)
                    .frame(maxWidth: .infinity)
                }
                .background(Color(uiColor: .systemGroupedBackground))
            }
        }
        .navigationTitle(String(localized: "使用趋势"))
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            if let account { await store.refresh(account) }
        }
        .task {
            reloadWindowTitles()
            reloadSamples()
        }
        .onChange(of: selectedWindow) { _, _ in reloadSamples() }
        .onChange(of: timeRange) { _, _ in reloadSamples() }
        .onChange(of: store.history.revision) { _, _ in
            reloadWindowTitles()
            reloadSamples()
        }
    }

    // MARK: - 控件

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            if windowTitles.count > 1 {
                Picker(
                    String(localized: "窗口"),
                    selection: Binding(
                        get: { selectedWindow ?? windowTitles.first ?? "" },
                        set: { selectedWindow = $0 }
                    )
                ) {
                    ForEach(windowTitles, id: \.self) { title in
                        Text(LocalizedSnapshotText.resolve(title)).tag(title)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("history-window-picker")
            } else if let title = windowTitles.first {
                HStack {
                    Text(String(localized: "窗口"))
                        .foregroundStyle(.secondary)
                    Text(LocalizedSnapshotText.resolve(title))
                        .fontWeight(.semibold)
                }
                .font(.subheadline)
            }

            Picker(String(localized: "时间范围"), selection: $timeRange) {
                ForEach(HistoryTimeRange.allCases) { range in
                    Text(range.title).tag(range)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("history-range-picker")
        }
        .tokenCard()
    }

    // MARK: - 图表

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(localized: "已用比例"))
                    .font(.headline)
                Spacer()
                Text(String(localized: "口径固定为已用 %"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if samples.isEmpty {
                chartEmptyState
            } else {
                QuotaTrendChartView(
                    samples: samples,
                    tint: Theme.providerTint(account?.provider ?? .claude),
                    rangeStart: rangeStart,
                    rangeEnd: .now,
                    timeRange: timeRange
                )
                if samples.count == 1 {
                    Label(String(localized: "仅有一次采样，再次刷新后即可绘制曲线。"), systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .tokenCard()
    }

    private var chartEmptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.largeTitle)
                .foregroundStyle(.tertiary)
            Text(String(localized: "还没有历史采样"))
                .font(.subheadline.weight(.semibold))
            Text(String(localized: "每次成功刷新都会记录一次额度快照。下拉刷新后即可看到曲线。"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
    }

    // MARK: - 预测

    private var predictionCard: some View {
        let prediction = ExhaustionPredictor.predict(
            samples: samples.map {
                ExhaustionPredictor.Sample(date: $0.capturedAt, usedPercent: $0.usedPercent)
            }
        )
        return VStack(alignment: .leading, spacing: 8) {
            Label(String(localized: "耗尽预测"), systemImage: "timer")
                .font(.headline)
                .foregroundStyle(.primary)
            Text(ExhaustionPredictor.statusText(prediction, now: .now))
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(prediction?.trend == .rising ? Color.orange : Color.primary)
            Text(String(localized: "基于最近 \(min(samples.count, ExhaustionPredictor.maxSamples)) 个采样线性拟合，仅供参考。"))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .tokenCard()
    }

    // MARK: - 空状态

    private var emptyWindows: some View {
        ContentUnavailableView {
            Label(String(localized: "暂无可追踪的额度窗口"), systemImage: "chart.xyaxis.line")
        } description: {
            Text(String(localized: "该账号只有余额数据，没有可记录百分比的额度窗口。"))
        }
        .padding(.top, 40)
    }

    // MARK: - 数据

    private func reloadWindowTitles() {
        var titles: [String] = []
        if let snapshot {
            titles = snapshot.usage.sortedWindows.compactMap { window in
                window.usedPercent == nil ? nil : window.title
            }
        }
        for title in store.history.windowTitles(accountID: accountID) where !titles.contains(title) {
            titles.append(title)
        }
        windowTitles = titles
        if let selectedWindow, titles.contains(selectedWindow) {
            return
        }
        selectedWindow = titles.first
    }

    private func reloadSamples() {
        guard let selectedWindow else {
            samples = []
            return
        }
        samples = store.history.samples(
            accountID: accountID,
            windowTitle: selectedWindow,
            since: rangeStart
        )
    }
}
