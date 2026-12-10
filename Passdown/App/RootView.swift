import SwiftUI

/// Shows sign-up, the app, or a recovery state depending on the session.
struct RootView: View {
    @Environment(SessionViewModel.self) private var session

    var body: some View {
        switch session.state {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.canvas)
        case .signedOut:
            OnboardingFlowView(entry: .welcome)
        case .needsProfile:
            OnboardingFlowView(entry: .profileSetup)
        case .restoreFailed:
            StateView(
                kind: .error,
                title: "Couldn't load your account",
                message: "Check your connection and try again.",
                actionTitle: "Retry"
            ) {
                Task { await session.restore() }
            }
            .background(Color.canvas)
        case .signedIn:
            MainTabView()
        case .awaitingApproval(let profile):
            NavigationStack {
                CommunityVerifyView(
                    viewModel: CommunityVerifyViewModel(communityService: AppServices.shared.community, authService: AppServices.shared.auth, resuming: profile),
                    onFinished: session.didSignIn
                )
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Sign out") { Task { await session.signOut() } }
                    }
                }
            }
        }
    }
}

#Preview("Signed out") {
    RootView().environment(SessionViewModel(authService: MockAuthService(), profileService: MockProfileService())).environment(NavigationRouter())
}

#Preview("Restore failed, Dark") {
    let session = SessionViewModel(
        authService: MockAuthService(session: AuthSession(userID: PreviewData.ava.id, email: nil)),
        profileService: MockProfileService(fetchError: URLError(.notConnectedToInternet))
    )
    RootView()
        .environment(session)
        .environment(NavigationRouter())
        .task { await session.restore() }
        .preferredColorScheme(.dark)
}

#Preview("Signed in, XXXL") {
    let session = SessionViewModel(
        authService: MockAuthService(session: AuthSession(userID: PreviewData.ava.id, email: nil)),
        profileService: MockProfileService(profile: PreviewData.ava)
    )
    RootView()
        .environment(session)
        .environment(NavigationRouter())
        .task { await session.restore() }
        .dynamicTypeSize(.accessibility5)
}
