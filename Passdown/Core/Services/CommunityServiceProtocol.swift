import Foundation

/// The result of a community member's identity check.
enum IdentityCheckResult: Sendable {
    case approved, pending, declined
}

enum CommunityError: LocalizedError, Equatable {
    case invalidPhone, invalidCode, notVerified, studentsOnly

    var errorDescription: String? {
        switch self {
        case .invalidPhone: String(localized: "Enter a US mobile number.")
        case .invalidCode: String(localized: "That code didn't match. Check the text and try again.")
        case .notVerified: String(localized: "Finish your identity check first.")
        case .studentsOnly: String(localized: "Only verified students can do that.")
        }
    }
}

protocol CommunityServiceProtocol: Sendable {
    func sendPhoneCode(to phone: String) async throws
    /// Signs the community member in; nil means they still need to set up their name.
    func verifyPhoneCode(phone: String, code: String) async throws -> Profile?
    func completeCommunityProfile(firstName: String, lastInitial: String) async throws -> Profile
    /// Stands in for the identity provider's result arriving by webhook.
    func completeIdentityCheck(result: IdentityCheckResult) async throws -> Profile
    /// Re-reads the profile, for "Check status" while a check is pending.
    func refreshIdentityStatus() async throws -> Profile
    func setVisibility(_ visibility: ListingVisibility, listingID: UUID) async throws -> Listing
}
