import Foundation

extension OfferSummary {
    /// What's on the table: "Desk lamp + $10", "$25 cash", "Storage ottoman", "Claim request", "Buy request for $15".
    var contentText: String {
        let cash = offer.cashDollars.formatted(.dollars)
        switch offer.kind {
        case .claim:
            return String(localized: "Claim request")
        case .buy:
            return String(localized: "Buy request for \(cash)")
        case .offer:
            let itemNames = items.map(\.listing.title).formatted(.list(type: .and))
            if items.isEmpty { return String(localized: "\(cash) cash") }
            if offer.cashDollars == 0 { return itemNames }
            return String(localized: "\(itemNames) + \(cash)")
        }
    }

    /// The line under a sent offer in Activity.
    var bidderStatusText: String {
        switch offer.status {
        case .pending: String(localized: "\(contentText) · Sent \(offer.createdAt.formatted(.relative(presentation: .named)))")
        case .accepted: String(localized: "\(contentText) · Accepted")
        case .closed: String(localized: "The seller chose another offer")
        case .declined: String(localized: "The seller declined this offer")
        case .withdrawn: String(localized: "You withdrew this offer")
        case .unavailable: String(localized: "An item you offered went to another trade")
        }
    }

    /// The Accepted screen's headline: "Sam's Storage ottoman is your match".
    var matchTitle: String {
        let name = bidder.firstName
        switch offer.kind {
        case .claim: return String(localized: "\(name) is claiming your \(listing.listing.title)")
        case .buy: return String(localized: "\(name) is buying your \(listing.listing.title)")
        case .offer where items.isEmpty: return String(localized: "\(name)'s \(offer.cashDollars.formatted(.dollars)) offer is your match")
        case .offer: return String(localized: "\(name)'s \(items.map(\.listing.title).formatted(.list(type: .and))) is your match")
        }
    }

    var reservedMessage: String {
        guard !items.isEmpty else {
            return String(localized: "\(listing.listing.title) is now reserved. Other bidders were told the listing closed.")
        }
        let reserved = ([listing] + items).map(\.listing.title).formatted(.list(type: .and))
        return String(localized: "\(reserved) are now reserved. Other bidders were told the listing closed.")
    }

    /// The chat header's reminder of the deal: "Mini fridge ↔ Storage ottoman", "IKEA desk · $25", "Desk fan · Free".
    var chatContextText: String {
        let title = listing.listing.title
        switch offer.kind {
        case .claim: return String(localized: "\(title) · Free")
        case .buy: return "\(title) · \(offer.cashDollars.formatted(.dollars))"
        case .offer where items.isEmpty: return "\(title) · \(offer.cashDollars.formatted(.dollars))"
        case .offer: return "\(title) \u{2194}\u{FE0E} \(items.map(\.listing.title).formatted(.list(type: .and)))"
        }
    }

    /// A reserved listing's line in My listings: "Sam's Storage ottoman accepted", "Chris's $25 buy request accepted".
    var acceptedRowText: String {
        let name = bidder.firstName
        switch offer.kind {
        case .claim: return String(localized: "\(name)'s claim accepted")
        case .buy: return String(localized: "\(name)'s \(offer.cashDollars.formatted(.dollars)) buy request accepted")
        case .offer: return String(localized: "\(name)'s \(contentText) accepted")
        }
    }
}
