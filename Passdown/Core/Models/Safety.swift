import Foundation

/// A suggested public place to meet, curated per campus.
struct MeetupSpot: Codable, Identifiable, Sendable, Hashable {
    let id: UUID
    let name: String
    let lat: Double
    let lng: Double
    /// "Open until 10 PM", "Well lit".
    let note: String
}

enum MeetupStatus: String, Codable, Sendable, Hashable {
    case proposed, confirmed, declined
}

struct Meetup: Codable, Identifiable, Sendable, Hashable {
    let id: UUID
    let chatID: UUID
    let spotID: UUID
    let proposedAt: Date
    let proposedBy: UUID
    var status: MeetupStatus

    enum CodingKeys: String, CodingKey {
        case id
        case chatID = "chat_id"
        case spotID = "spot_id"
        case proposedAt = "proposed_at"
        case proposedBy = "proposed_by"
        case status
    }
}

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
    case ratingNotAllowed, alreadyRated, invalidStars, blocked, meetupInPast

    var errorDescription: String? {
        switch self {
        case .ratingNotAllowed: String(localized: "You can rate an exchange once it's passed down.")
        case .alreadyRated: String(localized: "You've already rated this exchange.")
        case .invalidStars: String(localized: "Pick 1 to 5 stars.")
        case .blocked: String(localized: "You can't message this person.")
        case .meetupInPast: String(localized: "Pick a time that hasn't passed.")
        }
    }
}

protocol SafetyServiceProtocol: Sendable {
    func meetupSpots() async throws -> [MeetupSpot]
    func meetup(chatID: UUID) async throws -> Meetup?
    func proposeMeetup(chatID: UUID, spotID: UUID, at time: Date) async throws -> Meetup
    func respondToMeetup(id: UUID, confirm: Bool) async throws -> Meetup
    /// Passed-down exchanges I took part in and haven't rated yet.
    func unratedExchanges() async throws -> [OfferSummary]
    /// Returns the rated person's updated profile.
    func rate(offerID: UUID, stars: Int, feedback: String) async throws -> PublicProfile
    func report(_ report: ReportDraft) async throws
}
