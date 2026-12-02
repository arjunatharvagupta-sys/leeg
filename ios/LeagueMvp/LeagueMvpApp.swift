import SwiftUI

@main
struct LeagueMvpApp: App {
    var body: some Scene {
        WindowGroup {
            ZStack {
                AsciiBackgroundView()
                RootView()
            }
            .preferredColorScheme(.dark)
            .tint(.lime)
        }
    }
}
