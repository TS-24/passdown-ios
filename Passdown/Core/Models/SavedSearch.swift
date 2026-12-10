import Foundation

/// A Discover search someone kept, with how many new listings have matched it since they last looked.
struct SavedSearch: Codable, Identifiable, Sendable, Hashable {
    let id: UUID
    let userID: UUID
    /// Discover's search words; empty when only filters were set.
    let query: String
    let filters: FeedFilters
    var newMatchCount: Int
    let createdAt: Date
    /// New matches count from listings posted after this.
    var lastCheckedAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case query
        case filters
        case newMatchCount = "new_match_count"
        case createdAt = "created_at"
        case lastCheckedAt = "last_checked_at"
    }

    var request: FeedRequest {
        FeedRequest(filters: filters, query: query)
    }

    /// "Lamp · Decor · $20 or less": the words, then each filter.
    var summary: String {
        var parts: [String] = []
        if !query.isEmpty { parts.append(query.prefix(1).uppercased() + query.dropFirst()) }
        if let category = filters.category { parts.append(String(localized: category.displayName)) }
        if let maxPrice = filters.maxPrice { parts.append(FeedFilters.priceDescription(maxPrice)) }
        if let condition = filters.condition { parts.append(String(localized: condition.displayName)) }
        return parts.joined(separator: " · ")
    }
}

protocol SavedSearchServiceProtocol: Sendable {
    /// With no server to watch new listings, live mode counts new matches here.
    func savedSearches() async throws -> [SavedSearch]
    func saveSearch(_ request: FeedRequest) async throws -> SavedSearch
    func deleteSavedSearch(id: UUID) async throws
    /// Re-running a saved search clears its new-match count.
    func markSeen(id: UUID) async throws
    /// Anonymizes my profile, withdraws my listings, closes my offers, and signs me out (plan M16).
    /// Takes the password because Firebase only deletes a recent sign-in.
    func deleteAccount(password: String) async throws
}
