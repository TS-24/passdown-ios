import Foundation

/// Claims and buy requests are offers too (plan M7): one model, one Offer Board, one Accept.
enum OfferKind: String, Codable, Sendable, Hashable {
    case claim, buy, offer
}

enum OfferStatus: String, Codable, Sendable, Hashable {
    case pending, accepted, declined, withdrawn, closed, unavailable
}

struct Offer: Codable, Identifiable, Sendable, Hashable {
    let id: UUID
    let listingID: UUID
    let bidderID: UUID
    let kind: OfferKind
    var cashDollars: Int
    var itemIDs: [UUID]
    var note: String
    var status: OfferStatus
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case listingID = "listing_id"
        case bidderID = "bidder_id"
        case kind
        case cashDollars = "cash_dollars"
        case itemIDs = "item_ids"
        case note, status
        case createdAt = "created_at"
    }
}

/// What a bidder is about to send.
struct OfferDraft: Equatable, Sendable {
    var listingID: UUID
    var kind: OfferKind
    var cashDollars = 0
    var itemIDs: [UUID] = []
    var note = ""
}

/// An offer with everything its screens show: the listing, who sent it, and the offered items.
struct OfferSummary: Identifiable, Sendable, Hashable {
    let offer: Offer
    let listing: FeedListing
    let bidder: UserSummary
    let items: [FeedListing]

    var id: UUID { offer.id }

    /// A pending offer whose item went elsewhere can't be accepted (Review Focus 2).
    var hasUnavailableItem: Bool {
        offer.status == .pending && items.contains { $0.listing.status != .active }
    }
}

/// One of my listings with the offers waiting on it, for Activity > Received.
struct ReceivedListing: Identifiable, Sendable, Hashable {
    let listing: FeedListing
    let pendingCount: Int

    var id: UUID { listing.id }
}

enum OfferError: LocalizedError, Equatable {
    case itemUnavailable, alreadyAccepted, alreadyPending, notReserved
    case invalid([OfferValidationError])

    var errorDescription: String? {
        switch self {
        case .itemUnavailable: String(localized: "An item in this offer was reserved or withdrawn, so it can't be accepted.")
        case .alreadyAccepted: String(localized: "You've already accepted another offer on this listing.")
        case .alreadyPending: String(localized: "You already have a pending offer on this listing.")
        case .notReserved: String(localized: "Only a reserved listing can be marked Passed Down.")
        case .invalid: String(localized: "This offer doesn't fit what the seller accepts.")
        }
    }
}
