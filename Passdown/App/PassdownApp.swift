import SwiftUI

@main
struct PassdownApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var router = NavigationRouter()
    @State private var sessionViewModel = SessionViewModel(authService: AppServices.shared.auth, profileService: AppServices.shared.profile)

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(sessionViewModel)
                .environment(router)
                .onOpenURL { url in
                    guard let route = DeepLinkRouter.route(from: url) else { return }
                    router.open(route)
                }
                .task {
                    appDelegate.router = router
                    #if DEBUG
                    await UITestSupport.applyLaunchArguments(session: sessionViewModel)
                    #endif
                    await sessionViewModel.restore()
                }
        }
    }
}
