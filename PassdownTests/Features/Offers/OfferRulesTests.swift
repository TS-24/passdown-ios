import Foundation
import Testing
@testable import Passdown

/// One test per `submit_offer` rule, named after the server's pgTAP test with a `client_` prefix.
struct OfferRulesTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let bidderID = UUID()

    private func listing(_ options: [ExchangeOption], price: Int? = nil, bidDeadline: Date? = nil, ownerID: UUID = UUID()) -> Listing {
        Listing(
            id: UUID(), ownerID: ownerID, campusID: PreviewData.campusID, title: "Item", description: "",
            category: .other, condition: .good, options: options, priceDollars: price, bidDeadline: bidDeadline,
            availableUntil: now.addingTimeInterval(3 * 86_400), pickupAreaID: PreviewData.northCampus.id,
            visibility: .campusOnly, status: .active, createdAt: now, photos: []
        )
    }

    private func ownItem(status: ListingStatus = .active) -> Listing {
        var item = listing([.trade], ownerID: bidderID)
        item.status = status
        return item
    }

    private func errors(_ draft: OfferDraft, on target: Listing, items: [Listing] = []) -> [OfferValidationError] {
        OfferRules.validate(draft, listing: target, bidderID: bidderID, bidderListings: items, now: now)
    }

    /// The futon: $40 or a trade. A buy request at the price, an item, or an item plus cash all work; other cash doesn't.
    @Test func client_sell_plus_trade_takes_buy_item_or_item_plus_cash() {
        let futon = listing([.sell, .trade], price: 40)
        let item = ownItem()
        #expect(OfferRules.allowedContents(for: futon, now: now) == OfferContentRules(allowsItems: true, allowsCash: true, allowsCashOnly: false))
        #expect(errors(OfferDraft(listingID: futon.id, kind: .buy, cashDollars: 40), on: futon).isEmpty)
        #expect(errors(OfferDraft(listingID: futon.id, kind: .offer, itemIDs: [item.id]), on: futon, items: [item]).isEmpty)
        #expect(errors(OfferDraft(listingID: futon.id, kind: .offer, cashDollars: 10, itemIDs: [item.id]), on: futon, items: [item]).isEmpty)
        #expect(errors(OfferDraft(listingID: futon.id, kind: .offer, cashDollars: 35), on: futon).contains(.cashOnlyRequiresBid))
    }

    /// At the pickup deadline itself, nothing new can come in: not an offer, a claim, or a buy request.
    @Test func client_no_new_offers_at_pickup_deadline() {
        let item = ownItem()
        var futon = listing([.free, .sell, .trade], price: 40)
        futon.availableUntil = now
        let drafts = [
            OfferDraft(listingID: futon.id, kind: .claim),
            OfferDraft(listingID: futon.id, kind: .buy, cashDollars: 40),
            OfferDraft(listingID: futon.id, kind: .offer, itemIDs: [item.id]),
        ]
        for draft in drafts {
            #expect(errors(draft, on: futon, items: [item]).contains(.listingUnavailable))
        }
    }

    /// Bidding can close before pickup: cash bids stop then, while trades run until the pickup deadline.
    @Test func client_bidding_closes_before_pickup() {
        let item = ownItem()
        let lamp = listing([.trade, .bid], bidDeadline: now)
        #expect(errors(OfferDraft(listingID: lamp.id, kind: .offer, cashDollars: 20), on: lamp).contains(.biddingClosed))
        #expect(errors(OfferDraft(listingID: lamp.id, kind: .offer, itemIDs: [item.id]), on: lamp, items: [item]).isEmpty)
    }

    @Test func client_cash_only_requires_bid() {
        let sellTrade = listing([.sell, .trade], price: 30)
        #expect(errors(OfferDraft(listingID: sellTrade.id, kind: .offer, cashDollars: 20), on: sellTrade).contains(.cashOnlyRequiresBid))
    }

    @Test func client_trade_only_requires_item() {
        let tradeOnly = listing([.trade])
        #expect(errors(OfferDraft(listingID: tradeOnly.id, kind: .offer, cashDollars: 5), on: tradeOnly).contains(.tradeOnlyRequiresItem))
    }

    @Test func client_trade_only_allows_cash_top_up() {
        let tradeOnly = listing([.trade])
        let item = ownItem()
        #expect(errors(OfferDraft(listingID: tradeOnly.id, kind: .offer, cashDollars: 5, itemIDs: [item.id]), on: tradeOnly, items: [item]).isEmpty)
    }

    @Test func client_claim_requires_free() {
        let sell = listing([.sell], price: 15)
        #expect(errors(OfferDraft(listingID: sell.id, kind: .claim), on: sell).contains(.claimRequiresFree))
    }

    @Test func client_buy_cash_equals_asking_price() {
        let sell = listing([.sell], price: 15)
        #expect(errors(OfferDraft(listingID: sell.id, kind: .buy, cashDollars: 10), on: sell).contains(.buyMustMatchAskingPrice))
        #expect(errors(OfferDraft(listingID: sell.id, kind: .buy, cashDollars: 15), on: sell).isEmpty)
    }

    @Test func client_cannot_offer_items_you_do_not_own() {
        let trade = listing([.trade])
        let someoneElses = listing([.trade])
        #expect(errors(OfferDraft(listingID: trade.id, kind: .offer, itemIDs: [someoneElses.id]), on: trade).contains(.itemNotYours))
    }

    @Test func client_cannot_offer_reserved_item() {
        let trade = listing([.trade])
        let reserved = ownItem(status: .reserved)
        #expect(errors(OfferDraft(listingID: trade.id, kind: .offer, itemIDs: [reserved.id]), on: trade, items: [reserved]).contains(.itemUnavailable))
    }

    @Test func client_cannot_offer_on_own_listing() {
        let mine = listing([.free], ownerID: bidderID)
        #expect(errors(OfferDraft(listingID: mine.id, kind: .claim), on: mine).contains(.ownListing))
    }

    @Test func client_no_offers_after_bid_deadline() {
        let closedBid = listing([.bid], bidDeadline: now.addingTimeInterval(-60))
        #expect(errors(OfferDraft(listingID: closedBid.id, kind: .offer, cashDollars: 20), on: closedBid).contains(.biddingClosed))
    }

    @Test func client_empty_offer_rejected() {
        let bid = listing([.bid])
        #expect(errors(OfferDraft(listingID: bid.id, kind: .offer), on: bid).contains(.emptyOffer))
    }

    @Test func client_note_limited_to_280_characters() {
        let bid = listing([.bid])
        let draft = OfferDraft(listingID: bid.id, kind: .offer, cashDollars: 5, note: String(repeating: "a", count: 281))
        #expect(errors(draft, on: bid).contains(.noteTooLong))
    }

    @Test func mixedOfferOnMultiOptionListingIsValid() {
        let fridge = listing([.sell, .trade, .bid], price: 30, bidDeadline: now.addingTimeInterval(86_400))
        let lamp = ownItem()
        #expect(errors(OfferDraft(listingID: fridge.id, kind: .offer, cashDollars: 10, itemIDs: [lamp.id], note: "Works great"), on: fridge, items: [lamp]).isEmpty)
    }

    @Test func allowedContentsFollowOptions() {
        #expect(OfferRules.allowedContents(for: listing([.trade]), now: now) == OfferContentRules(allowsItems: true, allowsCash: true, allowsCashOnly: false))
        #expect(OfferRules.allowedContents(for: listing([.bid]), now: now) == OfferContentRules(allowsItems: true, allowsCash: true, allowsCashOnly: true))
        #expect(OfferRules.allowedContents(for: listing([.bid], bidDeadline: now.addingTimeInterval(-60)), now: now) == OfferContentRules(allowsItems: false, allowsCash: false, allowsCashOnly: false))
    }
}
