import UIKit
import Capacitor

// MARK: - Escena

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }

        window = UIWindow(windowScene: windowScene)
        window?.rootViewController = TroncoViewController()
        window?.makeKeyAndVisible()
        AppLock.shared.window = window
        AppLock.shared.showCover()

        SceneDelegateProxy.shared.scene(scene, willConnectTo: session, options: connectionOptions)
        for ctx in connectionOptions.urlContexts { OpenedFiles.shared.receive(ctx.url) }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        SceneDelegateProxy.shared.scene(scene, openURLContexts: URLContexts)
        for ctx in URLContexts { OpenedFiles.shared.receive(ctx.url) }
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        SceneDelegateProxy.shared.scene(scene, continue: userActivity)
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        AppLock.shared.autoUnlock()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        AppLock.shared.showCover()
    }
}
