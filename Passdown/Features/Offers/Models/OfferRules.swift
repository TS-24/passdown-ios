import Foundation

enum OfferValidationError: Hashable, Sendable {
    case ownListing, listingUnavailable
    case claimRequiresFree, buyRequiresSell, buyMustMatchAskingPrice
    case emptyOffer, itemsRequireTradeOrBid, cashOnlyRequiresBid, tradeOnlyRequiresItem, biddingClosed
    case itemNotYours, itemUnavailable
    case cashOutOfRange, noteTooLong
    case communityCashOnly
}

/// What the offer builder lets this listing receive.
struct OfferContentRules: Equatable, Sendable {
    var allowsItems: Bool
    var allowsCash: Bool
    var allowsCashOnly: Bool
}

/// The client copy of `submit_offer`'s rules, for instant validation. The server re-checks every one.
enum OfferRules {
    static let maxCashDollars = 10_000
    static let maxNoteLength = 280

    /// Trade takes items with an optional cash top-up; an open Bid takes items, cash, or both (Q10).
    static func allowedContents(for listing: Listing, bidderRole: Profile.Role = .student, now: Date) -> OfferContentRules {
        let trade = listing.options.contains(.trade)
        let bidOpen = listing.isAcceptingBids(now: now)
        // Community members offer cash only (plan M8), so without an open bid they have nothing to offer.
        guard bidderRole == .student else {
            return OfferContentRules(allowsItems: false, allowsCash: bidOpen, allowsCashOnly: bidOpen)
        }
        return OfferContentRules(allowsItems: trade || bidOpen, allowsCash: trade || bidOpen, allowsCashOnly: bidOpen)
    }

    static func validate(
        _ draft: OfferDraft, listing: Listing, bidderID: UUID, bidderRole: Profile.Role = .student, bidderListings: [Listing], now: Date
    ) -> [OfferValidationError] {
        var errors: [OfferValidationError] = []
        if listing.ownerID == bidderID { errors.append(.ownListing) }
        if listing.status != .active || listing.isExpired(now: now) { errors.append(.listingUnavailable) }
        switch draft.kind {
        case .claim:
            if !listing.options.contains(.free) { errors.append(.claimRequiresFree) }
        case .buy:
            if !listing.options.contains(.sell) {
                errors.append(.buyRequiresSell)
            } else if draft.cashDollars != listing.priceDollars {
                errors.append(.buyMustMatchAskingPrice)
            }
        case .offer:
            if bidderRole == .community && !draft.itemIDs.isEmpty { errors.append(.communityCashOnly) }
            errors += contentErrors(draft, listing: listing, now: now)
            errors += itemErrors(draft.itemIDs, bidderListings: bidderListings, now: now)
        }
        if !(0...maxCashDollars).contains(draft.cashDollars) { errors.append(.cashOutOfRange) }
        if draft.note.count > maxNoteLength { errors.append(.noteTooLong) }
        return errors
    }

    private static func contentErrors(_ draft: OfferDraft, listing: Listing, now: Date) -> [OfferValidationError] {
        let trade = listing.options.contains(.trade)
        let bid = listing.options.contains(.bid)
        let bidOpen = listing.isAcceptingBids(now: now)
        let hasItems = !draft.itemIDs.isEmpty

        guard hasItems || draft.cashDollars > 0 else { return [.emptyOffer] }
        var errors: [OfferValidationError] = []
        if hasItems && !trade && !bidOpen {
            errors.append(bid ? .biddingClosed : .itemsRequireTradeOrBid)
        }
        if !hasItems {
            if !bid { errors.append(.cashOnlyRequiresBid) }
            if bid && !bidOpen { errors.append(.biddingClosed) }
            if trade && !bidOpen { errors.append(.tradeOnlyRequiresItem) }
        }
        return errors
    }

    private static func itemErrors(_ itemIDs: [UUID], bidderListings: [Listing], now: Date) -> [OfferValidationError] {
        var errors: Set<OfferValidationError> = []
        for itemID in itemIDs {
            guard let item = bidderListings.first(where: { $0.id == itemID }) else {
                errors.insert(.itemNotYours)
                continue
            }
            if item.status != .active || item.isExpired(now: now) { errors.insert(.itemUnavailable) }
        }
        return errors.sorted { "\($0)" < "\($1)" }
    }
}
