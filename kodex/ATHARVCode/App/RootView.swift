import SwiftUI

/// The workspace stays alive underneath, so the terminal and editor keep their state.
struct RootView: View {
    @StateObject private var router = AppRouter()

    var body: some View {
        ZStack {
            ContentView()
                .allowsHitTesting(router.stage == .workspace)
                .accessibilityHidden(router.stage != .workspace)
            switch router.stage {
            case .intro:
                IntroAnimationView { router.go(.launcher) }
                    .transition(.opacity)
                    .zIndex(2)
            case .launcher:
                LauncherView()
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
                    .zIndex(1)
            case .workspace:
                EmptyView()
            }
        }
        .tint(BraceStyle.cyan)
        .environmentObject(router)
    }
}
