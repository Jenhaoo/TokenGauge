import SwiftUI

struct CountdownText: View {
    let date: Date?
    var interval: TimeInterval = 1
    var showsIcon: Bool = false
    var font: Font = .caption

    var body: some View {
        TimelineView(.periodic(from: .now, by: interval)) { context in
            if showsIcon {
                Label(Format.countdown(until: date, now: context.date), systemImage: "clock")
                    .font(font)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                Text(Format.countdown(until: date, now: context.date))
                    .font(font)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }
}
