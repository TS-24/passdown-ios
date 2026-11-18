import Combine
import Foundation
import OSLog

/// Community sign-up: phone, code, name, then the identity check and its pending or failed states.
@MainActor
final class CommunityVerifyViewModel: ObservableObject {
    enum Step: Hashable {
        case phone, code, profile, identity, pending, failed, verified
    }

    static let codeLength = 6
    static let maxFirstNameLength = 30
    private static let usDigits = 10
    private static let usCountryCode = "1"

    @Published private(set) var step: Step
    @Published var phone = ""
    @Published var code = "" {
        didSet {
            let digits = String(code.filter(\.isNumber).prefix(Self.codeLength))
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
    @Published private(set) var error: CommunityError?
    @Published private(set) var isLoading = false
    @Published private(set) var profile: Profile?

    private let communityService: CommunityServiceProtocol

    /// Resuming a signed-in member jumps straight to their identity status.
    init(communityService: CommunityServiceProtocol, resuming profile: Profile? = nil) {
        self.communityService = communityService
        self.profile = profile
        step = profile.map(Self.step(for:)) ?? .phone
    }

    /// The 10 national digits of a US number, or nil. Area codes never start with 0 or 1.
    var nationalNumber: String? {
        var digits = phone.filter(\.isNumber)
        if digits.count == Self.usDigits + 1, digits.hasPrefix(Self.usCountryCode) { digits.removeFirst() }
        guard digits.count == Self.usDigits, let first = digits.first, !"01".contains(first) else { return nil }
        return digits
    }

    var isPhoneValid: Bool { nationalNumber != nil }

    var canVerify: Bool { code.count == Self.codeLength && !isLoading }

    var canSaveProfile: Bool {
        let name = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty && name.count <= Self.maxFirstNameLength && lastInitial.count == 1 && !isLoading
    }

    /// Where the three-step progress bar sits: phone, identity, verified.
    var progressStep: Int {
        switch step {
        case .phone, .code, .profile: 1
        case .identity, .pending, .failed: 2
        case .verified: 3
        }
    }

    func sendCode() async {
        guard let national = nationalNumber else {
            error = .invalidPhone
            return
        }
        await run {
            try await communityService.sendPhoneCode(to: "+\(Self.usCountryCode)\(national)")
            step = .code
        }
    }

    func verifyCode() async {
        guard canVerify, let national = nationalNumber else { return }
        await run {
            let existing = try await communityService.verifyPhoneCode(phone: "+\(Self.usCountryCode)\(national)", code: code)
            profile = existing
            step = existing.map(Self.step(for:)) ?? .profile
        }
    }

    func saveProfile() async {
        guard canSaveProfile else { return }
        await run {
            let saved = try await communityService.completeCommunityProfile(
                firstName: firstName.trimmingCharacters(in: .whitespacesAndNewlines),
                lastInitial: lastInitial
            )
            profile = saved
            step = .identity
        }
    }

    func completeIdentityCheck(_ result: IdentityCheckResult) async {
        await run {
            let updated = try await communityService.completeIdentityCheck(result: result)
            profile = updated
            step = Self.step(for: updated)
        }
    }

    func checkStatus() async {
        await run {
            let updated = try await communityService.refreshIdentityStatus()
            profile = updated
            step = Self.step(for: updated)
        }
    }

    func retryIdentityCheck() {
        step = .identity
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
            self.error = .invalidCode
        }
    }

    private static func step(for profile: Profile) -> Step {
        switch profile.verification {
        case .community, .student: .verified
        case .pending: .pending
        case .failed: .failed
        case .unverified: .identity
        }
    }
}
