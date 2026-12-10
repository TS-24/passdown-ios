import SwiftUI

@main
struct PassdownApp: App {
    @State private var router = NavigationRouter()
    @State private var sessionViewModel = SessionViewModel(authService: AppServices.shared.auth, profileService: AppServices.shared.profile)

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(sessionViewModel)
                .environment(router)
                .onOpenURL { url in
                    if let code = DeepLinkRouter.inviteCode(from: url) {
                        // Invites are for joining, so a signed-in person has nothing to open.
                        if sessionViewModel.state == .signedOut { router.openInvite(code: code) }
                    } else if let route = DeepLinkRouter.route(from: url) {
                        router.open(route)
                    }
                }
                .task {
                    #if DEBUG
                    await UITestSupport.applyLaunchArguments(session: sessionViewModel)
                    #endif
                    await sessionViewModel.restore()
                }
        }
    }
}
