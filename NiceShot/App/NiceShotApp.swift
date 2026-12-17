import SwiftUI

@main
struct NiceShotApp: App {
    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(\.theme, .neon)
                .preferredColorScheme(.dark)
        }
    }
}
