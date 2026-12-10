import Foundation
import Testing
@testable import Passdown

@MainActor
final class TestClock {
    var now = Date(timeIntervalSince1970: 1_778_000_000)

    func advance(by seconds: TimeInterval) {
        now += seconds
    }
}

@MainActor
struct OnboardingViewModelTests {
    private let clock = TestClock()

    private func makeViewModel(
        authService: MockAuthService = MockAuthService(),
        profileService: MockProfileService = MockProfileService()
    ) -> OnboardingViewModel {
        let clock = clock
        return OnboardingViewModel(authService: authService, profileService: profileService, now: { clock.now })
    }

    private func makeFilledInViewModel(authService: MockAuthService) -> OnboardingViewModel {
        let viewModel = makeViewModel(authService: authService)
        viewModel.email = " Ava@Northlake.edu "
        viewModel.password = "correct horse"
        return viewModel
    }

    @Test func passwordResetGoesToTheTypedEmail() async {
        let authService = MockAuthService()
        let viewModel = makeFilledInViewModel(authService: authService)

        await viewModel.sendPasswordReset()

        #expect(await authService.passwordResetEmails == ["ava@northlake.edu"])
        #expect(viewModel.passwordResetEmail == "ava@northlake.edu")
        #expect(viewModel.error == nil)
    }

    @Test func passwordResetWaitsForAnEmail() async {
        let authService = MockAuthService()
        let viewModel = makeViewModel(authService: authService)
        viewModel.email = "ava@"

        await viewModel.sendPasswordReset()

        #expect(!viewModel.canSendPasswordReset)
        #expect(await authService.passwordResetEmails.isEmpty)
        #expect(viewModel.passwordResetEmail == nil)
    }

    @Test func passwordResetFailureShowsTheError() async {
        let viewModel = makeFilledInViewModel(authService: MockAuthService(passwordResetError: .network))

        await viewModel.sendPasswordReset()

        #expect(viewModel.error == .network)
        #expect(viewModel.passwordResetEmail == nil)
    }

    @Test func startAsksHowYouWillJoin() {
        let viewModel = makeViewModel()

        viewModel.start()
        #expect(viewModel.path == [.accountType])

        viewModel.chooseStudent()
        #expect(viewModel.path == [.accountType, .email])
    }

    @Test func communityChoiceOpensCommunityVerification() {
        let viewModel = makeViewModel()
        viewModel.start()

        viewModel.chooseCommunity()

        #expect(viewModel.path == [.accountType, .community])
    }

    @Test(arguments: ["ava@", "ava northlake.edu", "@northlake.edu", "ava@northlake"])
    func rejectsMalformedEmail(email: String) {
        let viewModel = makeViewModel()
        viewModel.email = email

        #expect(!viewModel.isEmailValid)
    }

    @Test func acceptsCampusEmail() {
        let viewModel = makeViewModel()
        viewModel.email = " Ava@Northlake.edu "

        #expect(viewModel.isEmailValid)
    }

    @Test func signInNeedsAnEmailAndAnEightCharacterPassword() {
        let viewModel = makeViewModel()
        viewModel.email = "ava@northlake.edu"

        viewModel.password = "1234567"
        #expect(!viewModel.canSignIn)

        viewModel.password = "12345678"
        #expect(viewModel.canSignIn)

        viewModel.email = "ava@"
        #expect(!viewModel.canSignIn)
    }

    @Test func newAccountChecksTheInbox() async {
        let authService = MockAuthService(signInResult: .success(.needsEmailVerification))
        let viewModel = makeFilledInViewModel(authService: authService)

        await viewModel.signIn()

        #expect(await authService.signInEmails == ["ava@northlake.edu"])
        #expect(viewModel.path == [.checkInbox])
    }

    @Test(arguments: [AuthError.domainNotAllowed, .wrongPassword, .tooManyAttempts])
    func signInErrorStaysOnEmailStep(error: AuthError) async {
        let viewModel = makeFilledInViewModel(authService: MockAuthService(signInResult: .failure(error)))

        await viewModel.signIn()

        #expect(viewModel.error == error)
        #expect(viewModel.path.isEmpty)
    }

    @Test func confirmedStudentWithoutProfileGoesToProfileSetup() async {
        let viewModel = makeFilledInViewModel(authService: MockAuthService(signInResult: .success(.signedIn(nil))))

        await viewModel.signIn()

        #expect(viewModel.path == [.profile])
    }

    @Test func returningUserSkipsProfileSetup() async {
        let viewModel = makeFilledInViewModel(authService: MockAuthService(signInResult: .success(.signedIn(PreviewData.ava))))

        await viewModel.signIn()

        #expect(viewModel.path == [.verified])
        #expect(viewModel.profile == PreviewData.ava)
    }

    @Test func checkingBeforeTappingTheLinkSaysSo() async {
        let authService = MockAuthService(checkResult: .success(.needsEmailVerification))
        let viewModel = makeFilledInViewModel(authService: authService)
        await viewModel.signIn()

        await viewModel.checkVerification()

        #expect(viewModel.error == .notVerifiedYet)
        #expect(viewModel.path == [.checkInbox])
    }

    @Test func checkingAfterTappingTheLinkGoesToProfileSetup() async {
        let viewModel = makeFilledInViewModel(authService: MockAuthService(checkResult: .success(.signedIn(nil))))
        await viewModel.signIn()

        await viewModel.checkVerification()

        #expect(viewModel.error == nil)
        #expect(viewModel.path == [.checkInbox, .profile])
    }

    @Test func resendIsThrottled() async {
        let authService = MockAuthService()
        let viewModel = makeFilledInViewModel(authService: authService)
        await viewModel.signIn()

        clock.advance(by: 10)
        await viewModel.resendVerificationEmail()
        #expect(await authService.resendCount == 0)
        #expect(viewModel.secondsUntilResend(at: clock.now) == 20)

        clock.advance(by: 21)
        await viewModel.resendVerificationEmail()
        #expect(await authService.resendCount == 1)
        #expect(viewModel.secondsUntilResend(at: clock.now) == 30)
    }

    @Test func profileNeedsFirstNameAndOneLetterInitial() {
        let viewModel = makeViewModel()
        viewModel.firstName = "  "
        viewModel.lastInitial = "L"
        #expect(!viewModel.canSaveProfile)

        viewModel.firstName = "Ava"
        viewModel.lastInitial = "lee"
        #expect(viewModel.lastInitial == "L")
        #expect(viewModel.canSaveProfile)
    }

    @Test func savingProfileShowsVerified() async {
        let viewModel = makeViewModel()
        viewModel.firstName = "Ava"
        viewModel.lastInitial = "L"

        await viewModel.saveProfile()

        #expect(viewModel.profile?.firstName == "Ava")
        #expect(viewModel.path.last == .verified)
    }
}
