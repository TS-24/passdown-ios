import UIKit
import UserNotifications

/// Receives notification taps, including the one that cold-launches the app, and hands their route to the router.
@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Set by the app once its router exists; a route that arrives earlier waits here.
    var router: NavigationRouter? {
        didSet {
            guard let router, let waitingRoute else { return }
            router.open(waitingRoute)
            self.waitingRoute = nil
        }
    }

    private var waitingRoute: Route?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let route = DeepLinkRouter.route(fromNotification: response.notification.request.content.userInfo) else { return }
        await open(route)
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    private func open(_ route: Route) {
        if let router {
            router.open(route)
        } else {
            waitingRoute = route
        }
    }
}
