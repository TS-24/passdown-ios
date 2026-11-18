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

    @Test func codeMustBeSixDigits() {
        let viewModel = makeViewModel()

        viewModel.code = "48210"
        #expect(!viewModel.canVerify)

        viewModel.code = "482106"
        #expect(viewModel.canVerify)
    }

    @Test func codeKeepsOnlySixDigits() {
        let viewModel = makeViewModel()
        viewModel.code = "48 21-0699"

        #expect(viewModel.code == "482106")
    }

    @Test func sendCodeMovesToCodeStep() async {
        let authService = MockAuthService()
        let viewModel = makeViewModel(authService: authService)
        viewModel.email = "ava@northlake.edu"

        await viewModel.sendCode()

        #expect(await authService.sentCodes == ["ava@northlake.edu"])
        #expect(viewModel.path == [.code])
    }

    @Test func domainNotAllowedStaysOnEmailStep() async {
        let viewModel = makeViewModel(authService: MockAuthService(sendError: .domainNotAllowed))
        viewModel.email = "ava@gmail.com"

        await viewModel.sendCode()

        #expect(viewModel.error == .domainNotAllowed)
        #expect(viewModel.path.isEmpty)
    }

    @Test func mapsExpiredCodeError() async {
        let viewModel = makeViewModel(authService: MockAuthService(verifyResult: .failure(.expiredCode)))
        viewModel.email = "ava@northlake.edu"
        await viewModel.sendCode()
        viewModel.code = "482106"

        await viewModel.verifyCode()

        #expect(viewModel.error == .expiredCode)
    }

    @Test func rejectedCodeAfterTenMinutesIsExpired() async {
        let viewModel = makeViewModel(authService: MockAuthService(verifyResult: .failure(.invalidCode)))
        viewModel.email = "ava@northlake.edu"
        await viewModel.sendCode()
        viewModel.code = "482106"
        clock.advance(by: 601)

        await viewModel.verifyCode()

        #expect(viewModel.error == .expiredCode)
    }

    @Test func resendIsThrottled() async {
        let authService = MockAuthService()
        let viewModel = makeViewModel(authService: authService)
        viewModel.email = "ava@northlake.edu"
        await viewModel.sendCode()

        clock.advance(by: 10)
        await viewModel.resendCode()
        #expect(await authService.sentCodes.count == 1)
        #expect(viewModel.secondsUntilResend(at: clock.now) == 20)

        clock.advance(by: 21)
        await viewModel.resendCode()
        #expect(await authService.sentCodes.count == 2)
    }

    @Test func newUserGoesToProfileSetup() async {
        let viewModel = makeViewModel(authService: MockAuthService(verifyResult: .success(nil)))
        viewModel.email = "ava@northlake.edu"
        await viewModel.sendCode()
        viewModel.code = "482106"

        await viewModel.verifyCode()

        #expect(viewModel.path == [.code, .profile])
    }

    @Test func returningUserSkipsProfileSetup() async {
        let viewModel = makeViewModel(authService: MockAuthService(verifyResult: .success(PreviewData.ava)))
        viewModel.email = "ava@northlake.edu"
        await viewModel.sendCode()
        viewModel.code = "482106"

        await viewModel.verifyCode()

        #expect(viewModel.path == [.code, .verified])
        #expect(viewModel.profile == PreviewData.ava)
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
