import Combine
import Foundation

/// Drives sign-up: school email and password, the inbox check, profile setup, then the verified screen.
@MainActor
final class OnboardingViewModel: ObservableObject {
    enum Step: Hashable {
        case accountType, community, email, checkInbox, profile, verified
    }

    static let minPasswordLength = 8
    static let resendCooldown: TimeInterval = 30
    static let maxFirstNameLength = 30

    @Published var path: [Step] = []
    @Published var email = ""
    @Published var password = ""
    @Published var firstName = ""
    @Published var lastInitial = "" {
        didSet {
            let initial = String(lastInitial.filter(\.isLetter).prefix(1)).uppercased()
            if initial != lastInitial { lastInitial = initial }
        }
    }
    @Published var classYear: Int?
    @Published private(set) var error: AuthError?
    @Published private(set) var isLoading = false
    @Published private(set) var verificationSentAt: Date?
    @Published private(set) var profile: Profile?
    /// Where the last reset link went, if that email has an account.
    @Published private(set) var passwordResetEmail: String?
    /// From an invite link, for the community path to start with.
    @Published private(set) var inviteCode = ""

    private let authService: AuthServiceProtocol
    private let profileService: ProfileServiceProtocol
    private let now: () -> Date

    init(authService: AuthServiceProtocol, profileService: ProfileServiceProtocol, now: @escaping () -> Date = Date.init) {
        self.authService = authService
        self.profileService = profileService
        self.now = now
    }

    var normalizedEmail: String {
        email.normalizedEmail
    }

    var isEmailValid: Bool {
        normalizedEmail.isPlausibleEmail
    }

    var canSignIn: Bool {
        isEmailValid && password.count >= Self.minPasswordLength && !isLoading
    }

    var canSaveProfile: Bool {
        let name = trimmedFirstName
        return !name.isEmpty && name.count <= Self.maxFirstNameLength && lastInitial.count == 1 && !isLoading
    }

    var classYearOptions: [Int] {
        let currentYear = Calendar.current.component(.year, from: now())
        return Array(currentYear...(currentYear + 5))
    }

    func secondsUntilResend(at date: Date) -> Int {
        guard let verificationSentAt else { return 0 }
        let remaining = verificationSentAt.addingTimeInterval(Self.resendCooldown).timeIntervalSince(date)
        return max(0, Int(remaining.rounded(.up)))
    }

    /// Welcome leads to "How will you join?" first (plan phase 7).
    func start() {
        path = [.accountType]
    }

    func chooseStudent() {
        path.append(.email)
    }

    func chooseCommunity() {
        path.append(.community)
    }

    /// An invite link skips straight to joining as a community member.
    func openInvite(code: String) {
        inviteCode = code
        path = [.accountType, .community]
    }

    func signIn() async {
        guard canSignIn else { return }
        guard let result = await perform({ try await self.authService.signIn(email: self.normalizedEmail, password: self.password) }) else { return }
        if result == .needsEmailVerification { verificationSentAt = now() }
        show(result)
    }

    var canSendPasswordReset: Bool {
        isEmailValid && !isLoading
    }

    func sendPasswordReset() async {
        guard canSendPasswordReset else { return }
        let email = normalizedEmail
        passwordResetEmail = nil
        guard await perform({ try await self.authService.sendPasswordReset(email: email) }) != nil else { return }
        passwordResetEmail = email
    }

    func checkVerification() async {
        guard !isLoading, let result = await perform({ try await self.authService.checkEmailVerification() }) else { return }
        guard result != .needsEmailVerification else {
            error = .notVerifiedYet
            return
        }
        show(result)
    }

    func resendVerificationEmail() async {
        guard secondsUntilResend(at: now()) == 0, !isLoading else { return }
        guard await perform({ try await self.authService.resendVerificationEmail() }) != nil else { return }
        verificationSentAt = now()
    }

    func saveProfile() async {
        guard canSaveProfile else { return }
        let saved = await perform {
            try await self.profileService.completeProfile(
                firstName: self.trimmedFirstName,
                lastInitial: self.lastInitial,
                classYear: self.classYear
            )
        }
        guard let saved else { return }
        profile = saved
        path.append(.verified)
    }

    private func show(_ result: SignInResult) {
        switch result {
        case .needsEmailVerification:
            path.append(.checkInbox)
        case .signedIn(nil):
            path.append(.profile)
        case .signedIn(let existingProfile?):
            profile = existingProfile
            path.append(.verified)
        }
    }

    /// Runs one auth call with the loading state, showing its error on failure.
    private func perform<Value>(_ operation: () async throws -> Value) async -> Value? {
        isLoading = true
        defer { isLoading = false }
        error = nil
        do {
            return try await operation()
        } catch {
            self.error = AuthError(error)
            return nil
        }
    }

    private var trimmedFirstName: String {
        firstName.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
