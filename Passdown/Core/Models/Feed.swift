import Foundation

/// Discover's filters. Each is optional, and together they narrow the search text's results.
struct FeedFilters: Codable, Hashable, Sendable {
    var category: ListingCategory?
    /// Free, or an asking price at or under this many dollars. Zero means free only.
    var maxPrice: Int?
    var condition: ItemCondition?

    static let priceChoices = [0, 10, 20, 40, 75, 100]

    enum CodingKeys: String, CodingKey {
        case category
        case maxPrice = "max_price"
        case condition
    }

    /// "$20 or less", or "Free" for zero, as Discover's price pill says it.
    static func priceDescription(_ dollars: Int) -> String {
        dollars == 0 ? String(localized: "Free") : String(localized: "\(dollars.formatted(.dollars)) or less")
    }

    var isEmpty: Bool { activeCount == 0 }

    var activeCount: Int {
        [category != nil, maxPrice != nil, condition != nil].filter { $0 }.count
    }

    /// Listings without a cash price (trade only, open to bids) never match a price filter, so they can't pass for free.
    func matches(_ listing: Listing) -> Bool {
        if let category, listing.category != category { return false }
        if let condition, listing.condition != condition { return false }
        guard let maxPrice else { return true }
        return switch listing.priceState {
        case .free: true
        case .asking(let dollars): dollars <= maxPrice
        case .openToBids, .tradeOnly: false
        }
    }
}

/// Keyset position in the feed's newest-first order, so pages stay stable while new listings arrive.
struct FeedCursor: Hashable, Sendable {
    let createdAt: Date
    let id: UUID
}

struct FeedRequest: Equatable, Sendable {
    static let pageSize = 10

    var filters = FeedFilters()
    var query = ""
    var cursor: FeedCursor?
    var limit = pageSize

    /// The filters, and every search word appearing in the title, description, or category name.
    func matches(_ listing: Listing) -> Bool {
        guard filters.matches(listing) else { return false }
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        let haystack = [listing.title, listing.description, String(localized: listing.category.displayName)]
        return words.allSatisfy { word in haystack.contains { $0.localizedStandardContains(word) } }
    }
}

struct FeedPage: Sendable {
    let items: [FeedListing]
    let nextCursor: FeedCursor?
}

/// A listing as other people see it: with its seller and a ready-to-load cover photo.
struct FeedListing: Identifiable, Sendable, Hashable {
    let listing: Listing
    let seller: UserSummary
    var coverPhotoURL: URL?
    /// Pending offers, claims, and buy requests ("4 offers").
    var responseCount = 0

    var id: UUID { listing.id }

    var cursor: FeedCursor {
        FeedCursor(createdAt: listing.createdAt, id: listing.id)
    }
}
