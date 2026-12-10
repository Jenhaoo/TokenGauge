import SwiftUI

@main
struct TokenGaugeWatchApp: App {
    @State private var session = WatchSessionController()

    var body: some Scene {
        WindowGroup {
            WatchRootView(session: session)
        }
    }
}
