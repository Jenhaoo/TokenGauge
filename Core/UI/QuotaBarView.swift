import SwiftUI

struct QuotaBarView: View {
    /// 进度条填充百分比，0...100。已用/剩余口径由调用方换算后传入。
    let fillPercent: Double
    let color: Color
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [color.opacity(0.92), color],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(height, proxy.size.width * min(1, max(0, fillPercent / 100))))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
