import Combine
import Foundation
import OSLog

/// Joining as a community member: the invite, the account and its email link, a name, then a
/// moderator's approval. Members who already joined sign in from the invite step.
@MainActor
final class CommunityVerifyViewModel: ObservableObject {
    enum Step: Hashable {
        case invite, account, signIn, checkInbox, profile, pending, failed, verified
    }

    static let maxFirstNameLength = 30

    @Published private(set) var step: Step
    @Published var inviteCode: String
    @Published private(set) var invite: InvitePreview?
    @Published var email = ""
    @Published var password = ""
    @Published var firstName = ""
    @Published var lastInitial = "" {
        didSet {
            let initial = String(lastInitial.filter(\.isLetter).prefix(1)).uppercased()
            if initial != lastInitial { lastInitial = initial }
        }
    }
    @Published private(set) var error: CommunityError?
    @Published private(set) var isLoading = false
    @Published private(set) var profile: Profile?

    private let communityService: CommunityServiceProtocol
    private let authService: AuthServiceProtocol

    /// Resuming a signed-in member jumps straight to their approval status.
    init(communityService: CommunityServiceProtocol, authService: AuthServiceProtocol, inviteCode: String = "", resuming profile: Profile? = nil) {
        self.communityService = communityService
        self.authService = authService
        self.inviteCode = inviteCode
        self.profile = profile
        step = profile.map(Self.step(for:)) ?? .invite
    }

    var canLookUpInvite: Bool {
        Invite.isWellFormed(Invite.normalizedCode(inviteCode)) && !isLoading
    }

    var canSubmitAccount: Bool {
        email.normalizedEmail.isPlausibleEmail && password.count >= OnboardingViewModel.minPasswordLength && !isLoading
    }

    var canSaveProfile: Bool {
        let name = trimmedFirstName
        return !name.isEmpty && name.count <= Self.maxFirstNameLength && lastInitial.count == 1 && !isLoading
    }

    /// Where the three-step progress bar sits: invite, account, approval.
    var progressStep: Int {
        switch step {
        case .invite, .signIn: 1
        case .account, .checkInbox, .profile: 2
        case .pending, .failed, .verified: 3
        }
    }

    /// An invite link fills in the code, so its preview shows without a tap.
    func lookUpLinkedInvite() async {
        guard step == .invite, invite == nil, canLookUpInvite else { return }
        await lookUpInvite()
    }

    func lookUpInvite() async {
        guard canLookUpInvite else { return }
        let code = Invite.normalizedCode(inviteCode)
        await run {
            invite = try await communityService.invitePreview(code: code)
            inviteCode = code
            step = .account
        }
    }

    /// Return on the password field does what the step's button does.
    func submitAccount() async {
        if step == .signIn {
            await signIn()
        } else {
            await createAccount()
        }
    }

    func createAccount() async {
        guard canSubmitAccount, let invite else { return }
        await run {
            show(try await communityService.signUp(inviteCode: invite.code, email: email.normalizedEmail, password: password))
        }
    }

    func chooseSignIn() {
        error = nil
        step = .signIn
    }

    func signIn() async {
        guard canSubmitAccount else { return }
        await run {
            show(try await authService.signIn(email: email.normalizedEmail, password: password))
        }
    }

    func checkVerification() async {
        await run {
            let result = try await authService.checkEmailVerification()
            guard result != .needsEmailVerification else { throw CommunityError.auth(.notVerifiedYet) }
            show(result)
        }
    }

    func resendVerificationEmail() async {
        await run { try await authService.resendVerificationEmail() }
    }

    func saveProfile() async {
        guard canSaveProfile, let invite else { return }
        await run {
            profile = try await communityService.completeCommunityProfile(
                inviteCode: invite.code, firstName: trimmedFirstName, lastInitial: lastInitial
            )
            step = .pending
        }
    }

    func checkStatus() async {
        await run {
            let updated = try await communityService.refreshApprovalStatus()
            profile = updated
            step = Self.step(for: updated)
        }
    }

    private func show(_ result: SignInResult) {
        switch result {
        case .needsEmailVerification:
            step = .checkInbox
        case .signedIn(nil) where invite == nil:
            // Signed in from the sign-in step, but never finished joining.
            step = .invite
            error = .finishJoining
        case .signedIn(nil):
            step = .profile
        case .signedIn(let existing?):
            profile = existing
            step = Self.step(for: existing)
        }
    }

    private func run(_ work: () async throws -> Void) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        error = nil
        do {
            try await work()
        } catch let communityError as CommunityError {
            error = communityError
        } catch {
            Logger.auth.error("Community sign-up step failed: \(error.localizedDescription, privacy: .private)")
            self.error = .auth(AuthError(error))
        }
    }

    private var trimmedFirstName: String {
        firstName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func step(for profile: Profile) -> Step {
        switch profile.verification {
        case .community, .student: .verified
        case .pending, .unverified: .pending
        case .failed: .failed
        }
    }
}
