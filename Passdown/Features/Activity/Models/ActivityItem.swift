import Foundation

/// One Activity row: the item, what happened in a sentence, a status label, and the one next step.
struct ActivityItem: Identifiable, Hashable, Sendable {
    enum Status: Hashable, Sendable {
        case needsResponse, waiting, accepted
        case passedDown, notChosen, declined, withdrawn, unavailable
    }

    enum Destination: Hashable, Sendable {
        /// The seller's review screen, with Accept and Decline.
        case receivedOffer(OfferSummary)
        case sentOffer(UUID)
        case chat(UUID)
    }

    let id: UUID
    let title: String
    let detail: String
    let status: Status
    let actionTitle: String
    let destination: Destination
    let thumbnail: FeedListing
    /// Orders rows newest first within a section.
    let date: Date
}

struct ActivitySection: Identifiable, Hashable, Sendable {
    enum Kind: Int, Hashable, Sendable, Comparable {
        case needsResponse, waitingForReply, readyForPickup, done

        static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    let kind: Kind
    let items: [ActivityItem]

    var id: Kind { kind }
}

extension ActivityItem.Status {
    var section: ActivitySection.Kind {
        switch self {
        case .needsResponse: .needsResponse
        case .waiting: .waitingForReply
        case .accepted: .readyForPickup
        case .passedDown, .notChosen, .declined, .withdrawn, .unavailable: .done
        }
    }
}

// MARK: - Sentences

extension ActivityItem {
    /// "Sam offered their storage ottoman for your mini fridge", "Ava asked to claim your storage bins".
    static func incoming(_ offer: OfferSummary) -> ActivityItem {
        let name = offer.bidder.firstName
        let item = offer.listing.listing.title.inlineTitle
        let cash = offer.offer.cashDollars.formatted(.dollars)
        let detail: String
        let action: String
        switch offer.offer.kind {
        case .claim:
            detail = String(localized: "\(name) asked to claim your \(item)")
            action = String(localized: "Review request")
        case .buy:
            detail = String(localized: "\(name) asked to buy your \(item) for \(cash)")
            action = String(localized: "Review request")
        case .offer where offer.items.isEmpty:
            detail = String(localized: "\(name) offered \(cash) for your \(item)")
            action = String(localized: "Review offer")
        case .offer:
            detail = String(localized: "\(name) offered their \(offer.offeredItemsText) for your \(item)")
            action = String(localized: "Review offer")
        }
        return ActivityItem(offer, detail: detail, status: .needsResponse, actionTitle: action, destination: .receivedOffer(offer))
    }

    /// "You offered your monitor + $5 for Ella's bookshelf", or how a finished offer ended.
    static func sent(_ offer: OfferSummary) -> ActivityItem {
        let seller = offer.listing.seller.firstName
        let status: Status = switch offer.offer.status {
        case .pending, .accepted: .waiting
        case .closed: .notChosen
        case .declined: .declined
        case .withdrawn: .withdrawn
        case .unavailable: .unavailable
        }
        let detail = switch status {
        case .notChosen: String(localized: "\(seller) chose another offer")
        case .declined: String(localized: "\(seller) declined this offer")
        case .withdrawn: String(localized: "You withdrew this offer")
        case .unavailable: String(localized: "An item you offered went to another trade")
        default: waitingText(offer)
        }
        return ActivityItem(offer, detail: detail, status: status, actionTitle: String(localized: "View offer"), destination: .sentOffer(offer.id))
    }

    /// An accepted exchange: ready for a public pickup, or already passed down.
    static func exchange(_ chat: ChatSummary) -> ActivityItem {
        let offer = chat.offer
        let name = chat.otherPerson.firstName
        let isSeller = offer.bidder.id == chat.otherPerson.id
        guard chat.chat.readOnlyAfter == nil else {
            let detail = isSeller ? String(localized: "You passed this down to \(name)") : String(localized: "\(name) passed this down to you")
            return ActivityItem(offer, id: chat.id, detail: detail, status: .passedDown, actionTitle: String(localized: "Open chat"), destination: .chat(chat.id))
        }
        let detail = switch (isSeller, offer.offer.kind) {
        case (true, .claim): String(localized: "You accepted \(name)'s claim. Meet at a public campus spot to hand it over.")
        case (true, .buy): String(localized: "You accepted \(name)'s buy request. Meet at a public campus spot to hand it over.")
        case (true, .offer): String(localized: "You accepted \(name)'s offer. Meet at a public campus spot to hand it over.")
        case (false, .claim): String(localized: "\(name) accepted your claim. Meet at a public campus spot to pick it up.")
        case (false, .buy): String(localized: "\(name) accepted your buy request. Meet at a public campus spot to pick it up.")
        case (false, .offer): String(localized: "\(name) accepted your offer. Meet at a public campus spot to pick it up.")
        }
        return ActivityItem(offer, id: chat.id, detail: detail, status: .accepted, actionTitle: String(localized: "Plan pickup"), destination: .chat(chat.id))
    }

    private static func waitingText(_ offer: OfferSummary) -> String {
        let seller = offer.listing.seller.firstName
        let item = offer.listing.listing.title.inlineTitle
        let cash = offer.offer.cashDollars.formatted(.dollars)
        return switch offer.offer.kind {
        case .claim: String(localized: "You asked to claim \(seller)'s \(item)")
        case .buy: String(localized: "You asked to buy \(seller)'s \(item) for \(cash)")
        case .offer where offer.items.isEmpty: String(localized: "You offered \(cash) for \(seller)'s \(item)")
        case .offer: String(localized: "You offered your \(offer.offeredItemsText) for \(seller)'s \(item)")
        }
    }

    private init(_ offer: OfferSummary, id: UUID? = nil, detail: String, status: Status, actionTitle: String, destination: Destination) {
        self.init(
            id: id ?? offer.id, title: offer.listing.listing.title, detail: detail, status: status, actionTitle: actionTitle,
            destination: destination, thumbnail: offer.listing, date: offer.offer.createdAt
        )
    }
}

extension OfferSummary {
    /// Pending on a listing that can still take it, so the seller has to Accept or Decline.
    var needsSellerResponse: Bool {
        offer.status == .pending && listing.listing.status == .active
    }
}

private extension OfferSummary {
    /// "storage ottoman", "adjustable desk lamp + $10".
    var offeredItemsText: String {
        let names = items.map(\.listing.title.inlineTitle).formatted(.list(type: .and))
        guard offer.cashDollars > 0 else { return names }
        return String(localized: "\(names) + \(offer.cashDollars.formatted(.dollars))")
    }
}

private extension String {
    /// A title used mid-sentence: "Mini fridge" becomes "mini fridge", but "IKEA desk" and "24\" monitor" stay as written.
    var inlineTitle: String {
        guard let first = first, let second = dropFirst().first, first.isUppercase, second.isLowercase else { return self }
        return first.lowercased() + dropFirst()
    }
}
