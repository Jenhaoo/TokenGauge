import SwiftUI

extension Animation {
    /// 展开/收起的统一动画：箭头旋转与内容高度共用同一曲线、时长与动画源。
    static let sectionCollapseDuration: Double = 0.28
    static let sectionCollapse = Animation.snappy(duration: sectionCollapseDuration)
}

/// 折叠内容容器：始终测量内容高度，展开时裁剪显示，收起后隐藏。
/// 收起后保留布局但用 `hidden()` 移出可见与辅助功能树。
struct CollapsibleContent<Content: View>: View {
    let isExpanded: Bool
    private let content: () -> Content
    @State private var contentHeight: CGFloat = 0
    @State private var showsContent: Bool
    @State private var visibilityToken = 0

    init(isExpanded: Bool, @ViewBuilder content: @escaping () -> Content) {
        self.isExpanded = isExpanded
        self.content = content
        _showsContent = State(initialValue: isExpanded)
    }

    var body: some View {
        Group {
            if showsContent {
                content()
            } else {
                content().hidden()
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            contentHeight = height
        }
        .frame(height: isExpanded ? (contentHeight > 0 ? contentHeight : nil) : 0, alignment: .top)
        .clipped()
        .onChange(of: isExpanded) { _, expanded in
            visibilityToken += 1
            if expanded {
                showsContent = true
                return
            }
            let token = visibilityToken
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(Animation.sectionCollapseDuration))
                guard visibilityToken == token else { return }
                showsContent = false
            }
        }
    }
}

/// 可折叠分组：箭头 + 标题 + 可选尾部控件 + 展开后的内容。
/// 折叠状态由调用方提供，列表可以在搜索或筛选时临时强制展开。
struct CollapsibleSectionView<Header: View, Trailing: View, Content: View>: View {
    let isExpanded: Bool
    let onToggle: (() -> Void)?
    let identifier: String?
    private let header: () -> Header
    private let trailing: () -> Trailing
    private let content: () -> Content

    init(
        isExpanded: Bool,
        onToggle: (() -> Void)? = nil,
        identifier: String? = nil,
        @ViewBuilder header: @escaping () -> Header,
        @ViewBuilder trailing: @escaping () -> Trailing,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.isExpanded = isExpanded
        self.onToggle = onToggle
        self.identifier = identifier
        self.header = header
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Button {
                    guard let onToggle else { return }
                    withAnimation(.sectionCollapse) { onToggle() }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .accessibilityHidden(true)
                        header()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(identifier ?? "")
                .accessibilityValue(isExpanded ? String(localized: "已展开") : String(localized: "已收起"))

                trailing()
            }

            CollapsibleContent(isExpanded: isExpanded) {
                content()
                    .padding(.top, 10)
            }
        }
    }
}

extension CollapsibleSectionView where Trailing == EmptyView {
    init(
        isExpanded: Bool,
        onToggle: (() -> Void)? = nil,
        identifier: String? = nil,
        @ViewBuilder header: @escaping () -> Header,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            isExpanded: isExpanded,
            onToggle: onToggle,
            identifier: identifier,
            header: header,
            trailing: { EmptyView() },
            content: content
        )
    }
}
