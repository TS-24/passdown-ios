import Foundation
import Testing
@testable import Passdown

struct TradeMatcherTests {
    private func listing(_ title: String, _ category: ListingCategory, _ options: [ExchangeOption] = [.trade], interests: String? = nil) -> Listing {
        let fridge = PreviewData.fridge
        return Listing(
            id: UUID(), ownerID: fridge.ownerID, campusID: fridge.campusID, title: title, description: "", category: category,
            condition: .good, options: options, availableUntil: fridge.availableUntil, pickupAreaID: fridge.pickupAreaID,
            visibility: .campusOnly, status: .active, createdAt: fridge.createdAt, photos: [], tradeInterests: interests
        )
    }

    @Test func sellersWhoAskedForItComeBeforeTheSameCategory() {
        let fridge = listing("Mini fridge", .appliances)
        let kettle = listing("Kettle", .appliances)
        let ottoman = listing("Storage ottoman", .furniture, interests: "a mini fridge or a lamp")

        let ranked = TradeMatcher.rank([kettle, ottoman], for: fridge) { $0 }

        #expect(ranked.map(\.candidate.id) == [ottoman.id, kettle.id])
        #expect(ranked.map(\.reason) == ["Seller accepts a mini fridge or a lamp", "Open to trades in Appliances"])
    }

    @Test func onlyTradeFriendlyListingsThatFitMatch() {
        let fridge = listing("Mini fridge", .appliances)
        let toaster = listing("Toaster", .appliances, [.free])
        let rug = listing("Rug", .decor)

        #expect(TradeMatcher.rank([toaster, rug], for: fridge) { $0 }.isEmpty)
    }
}
