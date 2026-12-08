import Foundation
import Testing
@testable import Passdown

/// Every listing shows one price state, so a trade-only listing never reads as free.
struct ListingPriceTests {
    @Test func eachOptionMixHasOnePriceState() {
        #expect(listing([.free, .trade]).priceState == .free)
        #expect(listing([.sell, .trade], price: 40).priceState == .asking(40))
        #expect(listing([.sell, .bid], price: 30).priceState == .asking(30))
        #expect(listing([.trade, .bid]).priceState == .openToBids)
        #expect(listing([.trade]).priceState == .tradeOnly)
    }

    @Test func tradeOnlyHasItsOwnLabel() {
        #expect(ListingPrice.free.text == "Free")
        #expect(ListingPrice.asking(40).text == "$40")
        #expect(ListingPrice.openToBids.text == "Open to bids")
        #expect(ListingPrice.tradeOnly.text == "Trade only")
    }

    private func listing(_ options: [ExchangeOption], price: Int? = nil) -> Listing {
        var listing = PreviewData.fridge
        listing.options = options
        listing.priceDollars = price
        return listing
    }
}
