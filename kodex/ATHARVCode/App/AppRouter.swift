import SwiftUI
import UIKit

/// Which screen is on top, plus anything the launcher asks the workspace to open.
final class AppRouter: ObservableObject {
    enum Stage { case intro, launcher, workspace }
    enum Request { case files, settings }

    @Published var stage: Stage = .intro
    @Published var request: Request?

    func go(_ next: Stage) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(.easeInOut(duration: 0.45)) { stage = next }
    }

    func open(_ request: Request) {
        self.request = request
        go(.workspace)
    }
}
