import Foundation

/// A search someone kept, with how many new listings have matched it since they last looked.
struct SavedSearch: Codable, Identifiable, Sendable, Hashable {
    let id: UUID
    let userID: UUID
    let query: String
    var newMatchCount: Int
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case query
        case newMatchCount = "new_match_count"
        case createdAt = "created_at"
    }
}

enum NotificationAuthorization: Sendable, Equatable {
    case notDetermined, denied, allowed
}

protocol SavedSearchServiceProtocol: Sendable {
    func savedSearches() async throws -> [SavedSearch]
    func saveSearch(query: String) async throws -> SavedSearch
    func deleteSavedSearch(id: UUID) async throws
    /// Re-running a saved search clears its new-match count.
    func markSeen(id: UUID) async throws
    /// Anonymizes my profile, withdraws my listings, closes my offers, and signs me out (plan M16).
    func deleteAccount() async throws
}
