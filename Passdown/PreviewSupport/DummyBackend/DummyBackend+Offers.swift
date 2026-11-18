import Foundation

/// Mirrors the plan's offer RPCs: `submit_offer`, `accept_offer`, `decline_offer`, `withdraw_offer`, `withdraw_listing`.
extension DummyBackend: OfferServiceProtocol {
    func submitOffer(_ draft: OfferDraft) async throws -> OfferSummary {
        let bidder = try requireCurrentUser()
        let listing = listings[try listingIndex(draft.listingID)]
        guard isVisible(listing) else { throw DummyBackendError.notFound }
        if bidder.role == .community && bidder.verification != .community { throw CommunityError.notVerified }
        let ownListings = listings.filter { $0.ownerID == bidder.id }
        let errors = OfferRules.validate(draft, listing: listing, bidderID: bidder.id, bidderRole: bidder.role, bidderListings: ownListings, now: .now)
        guard errors.isEmpty else { throw OfferError.invalid(errors) }
        guard !offers.contains(where: { $0.listingID == draft.listingID && $0.bidderID == bidder.id && $0.status == .pending }) else {
            throw OfferError.alreadyPending
        }
        let offer = Offer(
            id: UUID(), listingID: draft.listingID, bidderID: bidder.id, kind: draft.kind, cashDollars: draft.cashDollars,
            itemIDs: draft.itemIDs, note: draft.note, status: .pending, createdAt: .now
        )
        offers.append(offer)
        return try offerSummary(offer)
    }

    func acceptOffer(id: UUID) async throws -> OfferSummary {
        let index = try ownedOfferIndex(id)
        let offer = offers[index]
        let listingIndex = try listingIndex(offer.listingID)
        guard listings[listingIndex].status == .active else { throw OfferError.alreadyAccepted }
        guard offer.status == .pending, offer.itemIDs.allSatisfy(isActiveListing) else {
            if offer.status == .pending { offers[index].status = .unavailable }
            throw OfferError.itemUnavailable
        }

        let reservedIDs = Set([offer.listingID] + offer.itemIDs)
        for reservedID in reservedIDs {
            listings[try self.listingIndex(reservedID)].status = .reserved
        }
        offers[index].status = .accepted
        settleOffers(touching: reservedIDs, except: id)
        openChat(for: offers[index], sellerID: listings[listingIndex].ownerID)
        return try offerSummary(offers[index])
    }

    func declineOffer(id: UUID) async throws {
        let index = try ownedOfferIndex(id)
        guard offers[index].status == .pending else { return }
        offers[index].status = .declined
    }

    func withdrawOffer(id: UUID) async throws {
        let bidder = try requireCurrentUser()
        guard let index = offers.firstIndex(where: { $0.id == id && $0.bidderID == bidder.id }) else { throw DummyBackendError.notFound }
        guard offers[index].status == .pending else { return }
        offers[index].status = .withdrawn
    }

    func withdrawListing(id: UUID) async throws {
        let owner = try requireCurrentUser()
        let index = try listingIndex(id)
        guard listings[index].ownerID == owner.id else { throw DummyBackendError.notFound }
        listings[index].status = .withdrawn
        settleOffers(touching: [id], except: nil)
    }

    func sentOffers() async throws -> [OfferSummary] {
        let bidder = try requireCurrentUser()
        return try offers
            .filter { offer in offer.bidderID == bidder.id && !isBlocked(listings.first { $0.id == offer.listingID }?.ownerID ?? offer.bidderID) }
            .sorted { $0.createdAt > $1.createdAt }
            .map(offerSummary)
    }

    func receivedOffersByListing() async throws -> [ReceivedListing] {
        let owner = try requireCurrentUser()
        return listings
            .filter { listing in listing.ownerID == owner.id && offers.contains { $0.listingID == listing.id } }
            .sorted { $0.createdAt > $1.createdAt }
            .compactMap { listing in
                feedListing(listing).map { ReceivedListing(listing: $0, pendingCount: pendingCount(on: listing.id)) }
            }
    }

    func receivedOffers() async throws -> [OfferSummary] {
        let owner = try requireCurrentUser()
        let myListingIDs = Set(listings.filter { $0.ownerID == owner.id }.map(\.id))
        return try offers
            .filter { myListingIDs.contains($0.listingID) && !isBlocked($0.bidderID) }
            .sorted { $0.createdAt > $1.createdAt }
            .map(offerSummary)
    }

    /// Owners see every offer on their listing; anyone else sees only their own (the plan's RLS rule).
    func offers(forListing listingID: UUID) async throws -> [OfferSummary] {
        let viewer = try requireCurrentUser()
        let isOwner = listings.first { $0.id == listingID }?.ownerID == viewer.id
        return try offers
            .filter { $0.listingID == listingID && (isOwner || $0.bidderID == viewer.id) && !isBlocked($0.bidderID) }
            .sorted { $0.createdAt > $1.createdAt }
            .map(offerSummary)
    }

    /// The plan's `mark_passed_down`: the listing becomes Passed Down, its traded items become Traded,
    /// and the chat goes read-only a week later.
    func markPassedDown(listingID: UUID) async throws -> PassedDownResult {
        let owner = try requireCurrentUser()
        let index = try listingIndex(listingID)
        guard listings[index].ownerID == owner.id else { throw DummyBackendError.notFound }
        guard listings[index].status == .reserved,
              let accepted = offers.first(where: { $0.listingID == listingID && $0.status == .accepted }) else {
            throw OfferError.notReserved
        }
        let closedIDs = [listingID] + accepted.itemIDs
        for closedID in closedIDs {
            listings[try self.listingIndex(closedID)].status = .passedDown
        }
        if let chatIndex = chats.firstIndex(where: { $0.offerID == accepted.id }) {
            chats[chatIndex].readOnlyAfter = .now.addingTimeInterval(Self.chatReadOnlyDelay)
        }
        let titles = closedIDs.compactMap { id in listings.first { $0.id == id }?.title }
        return PassedDownResult(closedTitles: titles, exchangeCount: exchangeCount(for: owner.id))
    }

    /// Completed exchanges as either party: accepted offers whose listing was passed down.
    func exchangeCount(for userID: UUID) -> Int {
        priorExchangeCounts[userID, default: 0] + offers.filter { offer in
            guard offer.status == .accepted, let listing = listings.first(where: { $0.id == offer.listingID }) else { return false }
            return listing.status == .passedDown && (listing.ownerID == userID || offer.bidderID == userID)
        }.count
    }

    private static let chatReadOnlyDelay: TimeInterval = 7 * 86_400

    func pendingCount(on listingID: UUID) -> Int {
        offers.filter { $0.listingID == listingID && $0.status == .pending && !isBlocked($0.bidderID) }.count
    }

    /// Pending offers on a now-unavailable listing close; pending offers that use it as an item become unavailable.
    func settleOffers(touching listingIDs: Set<UUID>, except acceptedID: UUID?) {
        for index in offers.indices where offers[index].status == .pending && offers[index].id != acceptedID {
            if listingIDs.contains(offers[index].listingID) {
                offers[index].status = .closed
            } else if !listingIDs.isDisjoint(with: offers[index].itemIDs) {
                offers[index].status = .unavailable
            }
        }
    }

    private func ownedOfferIndex(_ id: UUID) throws -> Int {
        let owner = try requireCurrentUser()
        guard let index = offers.firstIndex(where: { $0.id == id }),
              listings.first(where: { $0.id == offers[index].listingID })?.ownerID == owner.id else {
            throw DummyBackendError.notFound
        }
        return index
    }

    private func isActiveListing(_ id: UUID) -> Bool {
        listings.first { $0.id == id }?.status == .active
    }

    func offerSummary(_ offer: Offer) throws -> OfferSummary {
        guard let listing = listings.first(where: { $0.id == offer.listingID }).flatMap(feedListing),
              let bidder = summary(of: offer.bidderID) else {
            throw DummyBackendError.notFound
        }
        let items = offer.itemIDs.compactMap { id in listings.first { $0.id == id }.flatMap(feedListing) }
        return OfferSummary(offer: offer, listing: listing, bidder: bidder, items: items)
    }
}
