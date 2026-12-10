import SwiftUI

/// Sign-up navigation: Welcome, email and password, inbox check, profile setup, verified.
struct OnboardingFlowView: View {
    enum Entry {
        /// Fresh install or signed out.
        case welcome
        /// Signed in but the profile was never finished.
        case profileSetup
    }

    let entry: Entry

    @Environment(SessionViewModel.self) private var session
    @Environment(NavigationRouter.self) private var router
    @StateObject private var viewModel: OnboardingViewModel

    init(
        entry: Entry,
        authService: AuthServiceProtocol = AppServices.shared.auth,
        profileService: ProfileServiceProtocol = AppServices.shared.profile
    ) {
        self.entry = entry
        _viewModel = StateObject(wrappedValue: OnboardingViewModel(authService: authService, profileService: profileService))
    }

    var body: some View {
        NavigationStack(path: $viewModel.path) {
            root
                .navigationDestination(for: OnboardingViewModel.Step.self) { step in
                    destination(for: step)
                }
        }
        .onChange(of: router.pendingInviteCode, initial: true) {
            guard let code = router.consumeInviteCode() else { return }
            viewModel.openInvite(code: code)
        }
    }

    @ViewBuilder
    private var root: some View {
        switch entry {
        case .welcome:
            WelcomeView(onGetStarted: viewModel.start)
        case .profileSetup:
            ProfileSetupView(viewModel: viewModel)
        }
    }

    @ViewBuilder
    private func destination(for step: OnboardingViewModel.Step) -> some View {
        switch step {
        case .accountType:
            AccountTypeView(onStudent: viewModel.chooseStudent, onCommunity: viewModel.chooseCommunity)
        case .community:
            CommunityVerifyView(
                viewModel: CommunityVerifyViewModel(
                    communityService: AppServices.shared.community, authService: AppServices.shared.auth, inviteCode: viewModel.inviteCode
                ),
                onFinished: session.didSignIn
            )
        case .email:
            VerifyEmailView(viewModel: viewModel)
        case .checkInbox:
            CheckInboxView(viewModel: viewModel)
        case .profile:
            ProfileSetupView(viewModel: viewModel)
        case .verified:
            if let profile = viewModel.profile, profile.role == .community {
                // A community member who signed in here sees their approval status instead.
                CommunityVerifyView(
                    viewModel: CommunityVerifyViewModel(communityService: AppServices.shared.community, authService: AppServices.shared.auth, resuming: profile),
                    onFinished: session.didSignIn
                )
            } else {
                VerifiedView(firstName: viewModel.profile?.firstName ?? "") {
                    if let profile = viewModel.profile {
                        session.didSignIn(profile)
                    }
                }
            }
        }
    }
}

#Preview("Light") {
    OnboardingFlowView(entry: .welcome, authService: MockAuthService(), profileService: MockProfileService())
        .environment(SessionViewModel(authService: MockAuthService(), profileService: MockProfileService()))
        .environment(NavigationRouter())
}

#Preview("Dark") {
    OnboardingFlowView(entry: .welcome, authService: MockAuthService(), profileService: MockProfileService())
        .environment(SessionViewModel(authService: MockAuthService(), profileService: MockProfileService()))
        .environment(NavigationRouter())
        .preferredColorScheme(.dark)
}

#Preview("XXXL") {
    OnboardingFlowView(entry: .profileSetup, authService: MockAuthService(), profileService: MockProfileService())
        .environment(SessionViewModel(authService: MockAuthService(), profileService: MockProfileService()))
        .dynamicTypeSize(.accessibility5)
}
