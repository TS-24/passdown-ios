import Foundation
import Testing
@testable import Passdown

@MainActor
struct SessionViewModelTests {
    private let session = AuthSession(userID: PreviewData.ava.id, email: "ava@northlake.edu")

    @Test func unverifiedCommunityMemberNeedsIdentity() async {
        var pending = DummySeed.Cast.linda
        pending = Profile(id: pending.id, campusID: pending.campusID, role: .community, firstName: "Linda", lastInitial: "R", classYear: nil, verification: .pending)
        let viewModel = SessionViewModel(
            authService: MockAuthService(session: AuthSession(userID: pending.id, email: nil)),
            profileService: MockProfileService(profile: pending)
        )

        await viewModel.restore()
        #expect(viewModel.state == .awaitingApproval(pending))

        viewModel.didSignIn(DummySeed.Cast.linda)
        #expect(viewModel.state == .signedIn(DummySeed.Cast.linda))
    }

    @Test func restoreWithoutSessionGoesToSignedOut() async {
        let viewModel = SessionViewModel(authService: MockAuthService(), profileService: MockProfileService())

        await viewModel.restore()

        #expect(viewModel.state == .signedOut)
    }

    @Test func restoreWithoutProfileGoesToNeedsProfile() async {
        let viewModel = SessionViewModel(authService: MockAuthService(session: session), profileService: MockProfileService())

        await viewModel.restore()

        #expect(viewModel.state == .needsProfile)
    }

    @Test func restoreWithProfileGoesToSignedIn() async {
        let viewModel = SessionViewModel(
            authService: MockAuthService(session: session),
            profileService: MockProfileService(profile: PreviewData.ava)
        )

        await viewModel.restore()

        #expect(viewModel.state == .signedIn(PreviewData.ava))
    }

    @Test func restoreFailureOffersRetry() async {
        let viewModel = SessionViewModel(
            authService: MockAuthService(session: session),
            profileService: MockProfileService(fetchError: URLError(.notConnectedToInternet))
        )

        await viewModel.restore()

        #expect(viewModel.state == .restoreFailed)
    }

    @Test func signOutReturnsToSignedOut() async {
        let viewModel = SessionViewModel(
            authService: MockAuthService(session: session),
            profileService: MockProfileService(profile: PreviewData.ava)
        )
        await viewModel.restore()

        await viewModel.signOut()

        #expect(viewModel.state == .signedOut)
    }
}
