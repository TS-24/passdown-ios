import Foundation
import Testing
@testable import Passdown

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func makeListing(_ title: String, options: [ExchangeOption], ownerID: UUID, status: ListingStatus = .active, bidDeadline: Date? = nil) -> Listing {
    Listing(
        id: UUID(), ownerID: ownerID, campusID: PreviewData.campusID, title: title, description: "",
        category: .other, condition: .good, options: options, priceDollars: nil, bidDeadline: bidDeadline,
        availableUntil: now.addingTimeInterval(3 * 86_400), pickupAreaID: PreviewData.northCampus.id,
        visibility: .campusOnly, status: status, createdAt: now, photos: []
    )
}

private func feedListing(_ listing: Listing) -> FeedListing {
    FeedListing(listing: listing, seller: UserSummary(PreviewData.jordan))
}

private func summary(of offer: Offer, on listing: Listing, items: [Listing] = []) -> OfferSummary {
    OfferSummary(offer: offer, listing: feedListing(listing), bidder: UserSummary(PreviewData.ava), items: items.map(feedListing))
}

@MainActor
struct OfferBuilderViewModelTests {
    private let bidderID = PreviewData.ava.id

    private func makeViewModel(for listing: Listing, ownListings: [Listing]) -> OfferBuilderViewModel {
        OfferBuilderViewModel(
            listing: feedListing(listing),
            bidderID: bidderID,
            offerService: SpyOfferService(),
            listingService: MockListingService(listings: ownListings),
            now: { now }
        )
    }

    @Test func noEligibleItemsShowsCashOnlyWhenBidAllowed() async {
        let viewModel = makeViewModel(for: makeListing("Fridge", options: [.bid], ownerID: UUID()), ownListings: [])

        await viewModel.load()

        #expect(viewModel.itemsState == .noneCashOnly)
        viewModel.cashText = "20"
        #expect(viewModel.canReview)
    }

    @Test func noEligibleItemsBlocksWhenTradeOnly() async {
        let viewModel = makeViewModel(for: makeListing("Lamp", options: [.trade], ownerID: UUID()), ownListings: [])

        await viewModel.load()

        #expect(viewModel.itemsState == .noneBlocked)
        viewModel.cashText = "20"
        #expect(!viewModel.canReview)
    }

    @Test func communityBidderGetsNoItemPicker() async {
        let viewModel = OfferBuilderViewModel(
            listing: feedListing(makeListing("Fridge", options: [.trade, .bid], ownerID: UUID())),
            bidderID: bidderID,
            bidderRole: .community,
            offerService: SpyOfferService(),
            listingService: MockListingService(listings: []),
            now: { now }
        )

        await viewModel.load()

        #expect(!viewModel.contentRules.allowsItems)
        viewModel.cashText = "30"
        #expect(viewModel.canReview)
    }

    @Test func reviewShowsEquation() async {
        let lamp = makeListing("Lamp", options: [.trade], ownerID: bidderID)
        let reserved = makeListing("Desk", options: [.sell], ownerID: bidderID, status: .reserved)
        let viewModel = makeViewModel(for: makeListing("Fridge", options: [.trade, .bid], ownerID: UUID()), ownListings: [lamp, reserved])

        await viewModel.load()
        viewModel.selectedItemIDs = [lamp.id]
        viewModel.cashText = "10"

        #expect(viewModel.eligibleItems.map(\.title) == ["Lamp"])
        #expect(viewModel.equation == OfferEquation(items: [lamp], cashDollars: 10))
        #expect(viewModel.canReview)
    }
}

@MainActor
struct OfferBoardViewModelTests {
    private let fridge = makeListing("Fridge", options: [.trade, .bid], ownerID: PreviewData.jordan.id)

    private func offer(_ status: OfferStatus = .pending, items: [UUID] = [], createdAt: Date = now) -> Offer {
        Offer(id: UUID(), listingID: fridge.id, bidderID: PreviewData.ava.id, kind: .offer, cashDollars: 10, itemIDs: items, note: "", status: status, createdAt: createdAt)
    }

    @Test func unavailableOfferCannotBeAccepted() async {
        let lamp = makeListing("Lamp", options: [.trade], ownerID: PreviewData.ava.id, status: .reserved)
        let unavailable = summary(of: offer(items: [lamp.id]), on: fridge, items: [lamp])
        let service = SpyOfferService(offersOnListing: [unavailable])
        let viewModel = OfferBoardViewModel(listing: feedListing(fridge), offerService: service)

        await viewModel.load()
        await viewModel.accept(unavailable)

        #expect(!viewModel.canAccept(unavailable))
        #expect(await service.acceptedIDs.isEmpty)
    }

    @Test func acceptAlreadyAcceptedShowsState() async {
        let pending = summary(of: offer(), on: fridge)
        let service = SpyOfferService(offersOnListing: [pending], acceptError: .alreadyAccepted)
        let viewModel = OfferBoardViewModel(listing: feedListing(fridge), offerService: service)

        await viewModel.load()
        await viewModel.accept(pending)

        #expect(viewModel.actionError == .alreadyAccepted)
        #expect(viewModel.acceptedOffer == nil)
    }

    @Test func declineRemovesFromPending() async {
        let first = summary(of: offer(createdAt: now), on: fridge)
        let second = summary(of: offer(createdAt: now.addingTimeInterval(-60)), on: fridge)
        let service = SpyOfferService(offersOnListing: [first, second])
        let viewModel = OfferBoardViewModel(listing: feedListing(fridge), offerService: service)

        await viewModel.load()
        await viewModel.decline(first)

        #expect(viewModel.pendingOffers.map(\.id) == [second.id])
        #expect(await service.declinedIDs == [first.id])
    }
}

@MainActor
struct ActivityViewModelTests {
    @Test func closedFilterGroupsEveryFinishedStatus() async {
        let listing = makeListing("Lamp", options: [.trade], ownerID: UUID())
        let statuses: [OfferStatus] = [.pending, .accepted, .closed, .declined, .withdrawn, .unavailable]
        let sent = statuses.map { status in
            summary(of: Offer(id: UUID(), listingID: listing.id, bidderID: PreviewData.ava.id, kind: .offer, cashDollars: 5, itemIDs: [], note: "", status: status, createdAt: now), on: listing)
        }
        let viewModel = ActivityViewModel(offerService: SpyOfferService(sent: sent), chatService: MockChatService())

        await viewModel.load()
        viewModel.sentFilter = .closed

        #expect(viewModel.filteredSent.map(\.offer.status) == [.closed, .declined, .withdrawn, .unavailable])
        viewModel.sentFilter = .pending
        #expect(viewModel.filteredSent.map(\.offer.status) == [.pending])
    }
}

private actor SpyOfferService: OfferServiceProtocol {
    private(set) var acceptedIDs: [UUID] = []
    private(set) var declinedIDs: [UUID] = []
    private var offersOnListing: [OfferSummary]
    private let sent: [OfferSummary]
    private let acceptError: OfferError?

    init(offersOnListing: [OfferSummary] = [], sent: [OfferSummary] = [], acceptError: OfferError? = nil) {
        self.offersOnListing = offersOnListing
        self.sent = sent
        self.acceptError = acceptError
    }

    func submitOffer(_ draft: OfferDraft) async throws -> OfferSummary { throw OfferError.invalid([]) }

    func acceptOffer(id: UUID) async throws -> OfferSummary {
        acceptedIDs.append(id)
        if let acceptError { throw acceptError }
        guard let offer = offersOnListing.first(where: { $0.id == id }) else { throw OfferError.itemUnavailable }
        return offer
    }

    func declineOffer(id: UUID) async throws {
        declinedIDs.append(id)
        offersOnListing.removeAll { $0.id == id }
    }

    func withdrawOffer(id: UUID) async throws {}
    func withdrawListing(id: UUID) async throws {}
    func sentOffers() async throws -> [OfferSummary] { sent }
    func receivedOffersByListing() async throws -> [ReceivedListing] { [] }
    func offers(forListing listingID: UUID) async throws -> [OfferSummary] { offersOnListing }
    func markPassedDown(listingID: UUID) async throws -> PassedDownResult { PassedDownResult(closedTitles: [], exchangeCount: 0) }
}
