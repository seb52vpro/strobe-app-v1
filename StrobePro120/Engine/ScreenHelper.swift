import UIKit

enum ScreenHelper {
    @MainActor
    static var activeScreen: UIScreen {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let active = scenes.first(where: { $0.activationState == .foregroundActive }) {
            return active.screen
        }
        if let anyScene = scenes.first {
            return anyScene.screen
        }
        return UIScreen.main
    }

    @MainActor
    static var hardwareMaxFPS: Int {
        activeScreen.maximumFramesPerSecond
    }
}
