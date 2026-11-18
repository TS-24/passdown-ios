import Foundation
import Testing
@testable import Passdown

struct ListingActionsTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let viewerID = UUID()

    private func listing(
        _ options: [ExchangeOption],
        price: Int? = nil,
        bidDeadline: Date? = nil,
        ownerID: UUID = UUID(),
        status: ListingStatus = .active,
        availableFor: TimeInterval = 3 * 86_400
    ) -> Listing {
        Listing(
            id: UUID(), ownerID: ownerID, campusID: PreviewData.campusID, title: "Item", description: "",
            category: .other, condition: .good, options: options, priceDollars: price, bidDeadline: bidDeadline,
            availableUntil: now.addingTimeInterval(availableFor), pickupAreaID: PreviewData.northCampus.id,
            visibility: .campusOnly, status: status, createdAt: now, photos: []
        )
    }

    private func actions(_ listing: Listing) -> ListingActionSet {
        ListingActions.actions(for: listing, viewerID: viewerID, now: now)
    }

    @Test func sellTradeBidShowsBuyAndOffer() {
        let fridge = listing([.sell, .trade, .bid], price: 30, bidDeadline: now.addingTimeInterval(86_400))
        #expect(actions(fridge) == ListingActionSet(actions: [.buy(30), .makeOffer]))
    }

    @Test func noActionsAtThePickupDeadline() {
        #expect(actions(listing([.free, .sell, .trade], price: 40, availableFor: 0)) == ListingActionSet(actions: [], closedReason: .expired))
    }

    @Test func freeOnlyShowsClaim() {
        #expect(actions(listing([.free])) == ListingActionSet(actions: [.claim]))
    }

    @Test func tradeOnlyShowsOffer() {
        #expect(actions(listing([.trade])) == ListingActionSet(actions: [.makeOffer]))
    }

    @Test func ownerSeesViewOffers() {
        let own = listing([.sell, .trade], price: 30, ownerID: viewerID)
        #expect(actions(own) == ListingActionSet(actions: [.viewOffers, .ownerMenu]))
    }

    @Test func bidAfterDeadlineWithoutOtherOptionsShowsClosed() {
        let closed = listing([.bid], bidDeadline: now.addingTimeInterval(-60))
        #expect(actions(closed) == ListingActionSet(actions: [], closedReason: .biddingClosed))
    }

    @Test func expiredListingShowsExpired() {
        let expired = listing([.free], availableFor: -60)
        #expect(actions(expired) == ListingActionSet(actions: [], closedReason: .expired))
    }

    @Test func reservedListingShowsUnavailable() {
        let reserved = listing([.sell], price: 10, status: .reserved)
        #expect(actions(reserved) == ListingActionSet(actions: [], closedReason: .unavailable))
    }
}
