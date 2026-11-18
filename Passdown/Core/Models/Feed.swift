import Foundation

enum FeedFilter: Hashable, Sendable {
    case all, free
    case category(ListingCategory)
    /// Free, or priced at or under this many dollars.
    case maxPrice(Int)

    static let communityPriceCeiling = 20

    /// Chips in display order: All, Free, then every category.
    static let chipOrder: [FeedFilter] = [.all, .free] + ListingCategory.allCases.map { .category($0) }

    /// Community members see Figma's shorter "Shared nearby" chip row.
    static func chips(for role: Profile.Role) -> [FeedFilter] {
        switch role {
        case .student: chipOrder
        case .community: [.all, .free, .maxPrice(communityPriceCeiling), .category(.furniture)]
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

    var filter: FeedFilter = .all
    var query = ""
    var cursor: FeedCursor?
    var limit = pageSize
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
