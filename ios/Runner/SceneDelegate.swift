import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    if let url = connectionOptions.urlContexts.first?.url { saveWidgetRoute(url) }
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    if let url = URLContexts.first?.url { saveWidgetRoute(url) }
  }

  private func saveWidgetRoute(_ url: URL) {
    guard url.scheme == "glucofree", let route = url.host else { return }
    UserDefaults(suiteName: "group.dev.tracciacgm.cgmApp")?.set(route, forKey: "pendingRoute")
  }
}
