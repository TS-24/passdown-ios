import Foundation

enum ListingAction: Hashable, Sendable {
    case claim
    case buy(Int)
    case makeOffer
    case viewOffers
    case ownerMenu
}

enum ListingClosedReason: Hashable, Sendable {
    case biddingClosed, expired, unavailable
}

struct ListingActionSet: Equatable, Sendable {
    var actions: [ListingAction]
    var closedReason: ListingClosedReason?
}

/// Which buttons a listing's detail screen offers this viewer.
enum ListingActions {
    static func actions(for listing: Listing, viewerID: UUID, viewerRole: Profile.Role = .student, now: Date) -> ListingActionSet {
        if listing.ownerID == viewerID {
            return ListingActionSet(actions: [.viewOffers, .ownerMenu])
        }
        guard listing.status == .active else { return ListingActionSet(actions: [], closedReason: .unavailable) }
        guard !listing.isExpired(now: now) else { return ListingActionSet(actions: [], closedReason: .expired) }

        var actions: [ListingAction] = []
        if listing.options.contains(.free) {
            actions.append(.claim)
        }
        if listing.options.contains(.sell), let price = listing.priceDollars {
            actions.append(.buy(price))
        }
        let canTrade = listing.options.contains(.trade) && viewerRole == .student
        if canTrade || listing.isAcceptingBids(now: now) {
            actions.append(.makeOffer)
        }
        let biddingClosed = listing.options.contains(.bid) && !listing.isAcceptingBids(now: now)
        return ListingActionSet(actions: actions, closedReason: actions.isEmpty && biddingClosed ? .biddingClosed : nil)
    }
}

extension Listing {
    /// After the bid deadline no new bids arrive, though the seller can still accept until "available until".
    func isAcceptingBids(now: Date) -> Bool {
        guard options.contains(.bid) else { return false }
        guard let bidDeadline else { return true }
        return bidDeadline > now
    }
}
