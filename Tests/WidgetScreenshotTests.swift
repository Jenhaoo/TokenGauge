import XCTest
import SwiftUI
import UIKit
@testable import TokenGauge

/// 在模拟器进程内按系统小组件尺寸渲染内容视图，产出 .verify/shots 下的截图。
/// 模拟器命令行没有添加主屏小组件的接口，因此这里验证的是小组件视图本身。
@MainActor
final class WidgetScreenshotTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testRenderWidgetScreenshots() throws {
        let snapshot = sampleSnapshot()

        try render(
            SmallQuotaWidgetView(snapshot: snapshot, now: now),
            size: CGSize(width: 170, height: 170),
            name: "widget-small.png"
        )
        try render(
            MediumQuotaWidgetView(snapshot: snapshot, now: now),
            size: CGSize(width: 364, height: 170),
            name: "widget-medium.png"
        )
        try render(
            SmallQuotaWidgetView(snapshot: sampleSnapshot(displayMode: .remaining), now: now),
            size: CGSize(width: 170, height: 170),
            name: "widget-remaining.png"
        )
        try render(
            MediumQuotaWidgetView(snapshot: sampleSnapshot(displayMode: .remaining), now: now),
            size: CGSize(width: 364, height: 170),
            name: "widget-medium-remaining.png"
        )
    }

    private func render(_ view: some View, size: CGSize, name: String) throws {
        let content = view
            .frame(width: size.width, height: size.height)
            .background(widgetBackground)

        let renderer = ImageRenderer(content: content)
        renderer.scale = 3
        let image = try XCTUnwrap(renderer.uiImage)
        let data = try XCTUnwrap(image.pngData())

        let fileManager = FileManager.default
        var destinations: [URL] = []
        if let directory = ProcessInfo.processInfo.environment["WIDGET_SHOTS_DIR"] {
            destinations.append(URL(fileURLWithPath: directory).appendingPathComponent(name))
        }
        // 仓库内 .verify/shots：从测试文件位置向上两级。
        destinations.append(
            URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent(".verify/shots")
                .appendingPathComponent(name)
        )
        destinations.append(fileManager.temporaryDirectory.appendingPathComponent(name))

        var savedURL: URL?
        for destination in destinations {
            do {
                try fileManager.createDirectory(
                    at: destination.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
                try data.write(to: destination)
                savedURL = destination
                break
            } catch {
                continue
            }
        }

        let url = try XCTUnwrap(savedURL, "无法写入 \(name)")
        print("WIDGET_SHOT \(url.path)")
    }

    private var widgetBackground: some View {
        LinearGradient(
            colors: [
                Color(uiColor: .secondarySystemGroupedBackground),
                Color(uiColor: .systemGroupedBackground)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func sampleSnapshot(displayMode: QuotaDisplayMode? = nil) -> WidgetSnapshot {
        WidgetSnapshot(
            schemaVersion: WidgetSnapshot.currentSchemaVersion,
            updatedAt: now,
            accounts: [
                WidgetAccountSnapshot(
                    id: UUID(),
                    name: "Workspace",
                    provider: .gemini,
                    windows: [
                        WidgetQuotaWindow(
                            id: "gemini_pro",
                            title: "Pro",
                            usedPercent: 92,
                            resetAt: now.addingTimeInterval(5 * 3600)
                        )
                    ],
                    balance: nil,
                    updatedAt: now
                ),
                WidgetAccountSnapshot(
                    id: UUID(),
                    name: "Coding Plan",
                    provider: .alibaba,
                    windows: [
                        WidgetQuotaWindow(
                            id: "alibaba_session",
                            title: "5 小时窗口",
                            usedPercent: 88,
                            resetAt: now.addingTimeInterval(44 * 60)
                        )
                    ],
                    balance: nil,
                    updatedAt: now
                ),
                WidgetAccountSnapshot(
                    id: UUID(),
                    name: "工作",
                    provider: .claude,
                    windows: [
                        WidgetQuotaWindow(
                            id: "claude_session",
                            title: "5 小时窗口",
                            usedPercent: 82,
                            resetAt: now.addingTimeInterval(2 * 3600 + 14 * 60)
                        )
                    ],
                    balance: nil,
                    updatedAt: now
                ),
                WidgetAccountSnapshot(
                    id: UUID(),
                    name: "按量账户",
                    provider: .deepseek,
                    windows: [],
                    balance: WidgetBalanceSnapshot(amount: Decimal(string: "42.60")!, currency: "CNY"),
                    updatedAt: now
                )
            ],
            displayMode: displayMode
        )
    }
}
