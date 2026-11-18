import Foundation

/// What a plain-language search asked for, as the parse step understood it.
struct SearchIntent: Equatable, Sendable {
    var keywords: [String] = []
    var categories: Set<ListingCategory> = []
    var maxPriceDollars: Int?
    var freeOnly = false
    var wantsTrade = false
    var pickupAreaIDs: Set<UUID> = []
    var availableWithinDays: Int?
}

/// A listing and the one-line reason it matched ("$20 · North Campus · pickup this week").
struct SearchResult: Identifiable, Sendable, Hashable {
    let listing: FeedListing
    let reason: String

    var id: UUID { listing.id }
}

struct SearchResponse: Sendable, Equatable {
    let query: String
    let intent: SearchIntent
    let results: [SearchResult]
    /// True when ranking fell back to plain keywords, so the screen says "Showing keyword matches".
    let isKeywordFallback: Bool
}

/// A trade-friendly listing my item could get me, and why.
struct TradeMatch: Identifiable, Sendable, Hashable {
    let listing: FeedListing
    let reason: String

    var id: UUID { listing.id }
}

protocol SearchServiceProtocol: Sendable {
    func search(_ query: String) async throws -> SearchResponse
    /// Uses only listing data, never anyone's searches (Figma's privacy rule).
    func tradeMatches(for listingID: UUID) async throws -> [TradeMatch]
}
