import Combine
import Foundation

/// Drives sign-up: school email, 6-digit code, profile setup, then the verified screen.
@MainActor
final class OnboardingViewModel: ObservableObject {
    enum Step: Hashable {
        case accountType, community, email, code, profile, verified
    }

    static let codeLength = 6
    static let resendCooldown: TimeInterval = 30
    static let codeLifetime: TimeInterval = 10 * 60
    static let maxFirstNameLength = 30

    @Published var path: [Step] = []
    @Published var email = ""
    @Published var code = "" {
        didSet {
            let digits = String(code.filter { ("0"..."9").contains($0) }.prefix(Self.codeLength))
            if digits != code { code = digits }
        }
    }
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
    @Published private(set) var codeSentAt: Date?
    @Published private(set) var profile: Profile?

    private var codeSentTo: String?
    private let authService: AuthServiceProtocol
    private let profileService: ProfileServiceProtocol
    private let now: () -> Date

    init(authService: AuthServiceProtocol, profileService: ProfileServiceProtocol, now: @escaping () -> Date = Date.init) {
        self.authService = authService
        self.profileService = profileService
        self.now = now
    }

    var normalizedEmail: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    var isEmailValid: Bool {
        normalizedEmail.wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]{2,}/) != nil
    }

    var canVerify: Bool {
        code.count == Self.codeLength && !isLoading
    }

    var canSaveProfile: Bool {
        let name = trimmedFirstName
        return !name.isEmpty && name.count <= Self.maxFirstNameLength && lastInitial.count == 1 && !isLoading
    }

    var codeExpiresAt: Date? {
        codeSentAt?.addingTimeInterval(Self.codeLifetime)
    }

    var classYearOptions: [Int] {
        let currentYear = Calendar.current.component(.year, from: now())
        return Array(currentYear...(currentYear + 5))
    }

    func secondsUntilResend(at date: Date) -> Int {
        guard let codeSentAt else { return 0 }
        let remaining = codeSentAt.addingTimeInterval(Self.resendCooldown).timeIntervalSince(date)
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

    func sendCode() async {
        guard isEmailValid, !isLoading else { return }
        // Going back and forward again within the cooldown reuses the code already sent.
        let alreadySent = codeSentTo == normalizedEmail && secondsUntilResend(at: now()) > 0
        if !alreadySent {
            guard await requestCode() else { return }
        }
        path.append(.code)
    }

    func resendCode() async {
        guard secondsUntilResend(at: now()) == 0, !isLoading else { return }
        code = ""
        await requestCode()
    }

    func verifyCode() async {
        guard canVerify else { return }
        isLoading = true
        defer { isLoading = false }
        error = nil
        do {
            if let existingProfile = try await authService.verifyEmailCode(email: normalizedEmail, code: code) {
                profile = existingProfile
                path.append(.verified)
            } else {
                path.append(.profile)
            }
        } catch {
            self.error = codeError(from: error)
        }
    }

    /// Recovery for a wrong code: clear it so the student can type again.
    func clearCode() {
        code = ""
        error = nil
    }

    func saveProfile() async {
        guard canSaveProfile else { return }
        isLoading = true
        defer { isLoading = false }
        error = nil
        do {
            profile = try await profileService.completeProfile(
                firstName: trimmedFirstName,
                lastInitial: lastInitial,
                classYear: classYear
            )
            path.append(.verified)
        } catch {
            self.error = AuthError(error)
        }
    }

    private var trimmedFirstName: String {
        firstName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @discardableResult
    private func requestCode() async -> Bool {
        isLoading = true
        defer { isLoading = false }
        error = nil
        do {
            try await authService.sendEmailCode(to: normalizedEmail)
            codeSentAt = now()
            codeSentTo = normalizedEmail
            return true
        } catch {
            self.error = AuthError(error)
            return false
        }
    }

    /// The server reports wrong and expired codes the same way, so the local clock decides.
    private func codeError(from error: Error) -> AuthError {
        let mapped = AuthError(error)
        guard mapped == .invalidCode, let codeExpiresAt, now() >= codeExpiresAt else { return mapped }
        return .expiredCode
    }
}
