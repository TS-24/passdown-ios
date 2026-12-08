import Foundation

/// A way a student lets someone get an item. A listing can offer several at once.
enum ExchangeOption: String, CaseIterable, Codable, Sendable {
    case free, sell, trade, bid

    var displayName: LocalizedStringResource {
        switch self {
        case .free: "Free"
        case .sell: "Sell"
        case .trade: "Trade"
        case .bid: "Bid"
        }
    }

    /// Free leads so giving away and trading read as first-class next to selling.
    var sortOrder: Int {
        switch self {
        case .free: 0
        case .sell: 1
        case .trade: 2
        case .bid: 3
        }
    }
}
