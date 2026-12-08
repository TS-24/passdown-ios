import Foundation

/// The one price a listing shows. Trade-only and bid-only listings have no cash price, so they get
/// their own states instead of reading as free.
enum ListingPrice: Hashable, Sendable {
    case free
    case asking(Int)
    case openToBids
    case tradeOnly

    var text: String {
        switch self {
        case .free: String(localized: "Free")
        case .asking(let dollars): dollars.formatted(.dollars)
        case .openToBids: String(localized: "Open to bids")
        case .tradeOnly: String(localized: "Trade only")
        }
    }

    /// The option whose color the price takes.
    var option: ExchangeOption {
        switch self {
        case .free: .free
        case .asking: .sell
        case .openToBids: .bid
        case .tradeOnly: .trade
        }
    }
}

extension Listing {
    var priceState: ListingPrice {
        if options.contains(.free) { return .free }
        if options.contains(.sell), let priceDollars { return .asking(priceDollars) }
        if options.contains(.bid) { return .openToBids }
        return .tradeOnly
    }
}
