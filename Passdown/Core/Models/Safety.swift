import Foundation

struct Rating: Codable, Identifiable, Sendable, Hashable {
    static let starRange = 1...5
    static let maxFeedbackLength = 280

    let id: UUID
    let offerID: UUID
    let raterID: UUID
    let rateeID: UUID
    let stars: Int
    let feedback: String
    let createdAt: Date
}

/// Figma's five report reasons.
enum ReportReason: String, Codable, CaseIterable, Sendable, Hashable {
    case suspectedScam = "suspected_scam"
    case paymentBeforeMeeting = "payment_before_meeting"
    case harassment
    case misleadingListing = "misleading_listing"
    case somethingElse = "something_else"
}

struct ReportDraft: Sendable, Equatable {
    let targetUserID: UUID
    var listingID: UUID?
    var chatID: UUID?
    var reason: ReportReason
    var details = ""
    var alsoBlock: Bool
}

enum SafetyError: LocalizedError, Equatable {
    case ratingNotAllowed, alreadyRated, invalidStars, blocked

    var errorDescription: String? {
        switch self {
        case .ratingNotAllowed: String(localized: "You can rate an exchange once it's passed down.")
        case .alreadyRated: String(localized: "You've already rated this exchange.")
        case .invalidStars: String(localized: "Pick 1 to 5 stars.")
        case .blocked: String(localized: "You can't message this person.")
        }
    }
}

protocol SafetyServiceProtocol: Sendable {
    /// Passed-down exchanges I took part in and haven't rated yet.
    func unratedExchanges() async throws -> [OfferSummary]
    /// Returns the rated person's updated profile.
    func rate(offerID: UUID, stars: Int, feedback: String) async throws -> PublicProfile
    func report(_ report: ReportDraft) async throws
}
