import Foundation
import Testing
@testable import Passdown

struct ExchangeOptionTests {
    @Test func sortOrderPutsFreeFirst() {
        let unsorted: [ExchangeOption] = [.bid, .trade, .sell, .free]

        #expect(unsorted.sorted { $0.sortOrder < $1.sortOrder } == [.free, .sell, .trade, .bid])
    }

    @Test(arguments: ExchangeOption.allCases)
    func everyOptionHasLocalizedName(option: ExchangeOption) {
        var name = option.displayName
        name.locale = Locale(identifier: "en")

        #expect(!String(localized: name).isEmpty)
    }
}
