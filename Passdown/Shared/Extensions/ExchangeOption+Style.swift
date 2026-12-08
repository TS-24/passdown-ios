import SwiftUI

extension ExchangeOption {
    var tint: Color {
        switch self {
        case .free: .optionFree
        case .sell: .optionSell
        case .trade: .optionTrade
        case .bid: .optionBid
        }
    }

    var softTint: Color {
        switch self {
        case .free: .optionFreeSoft
        case .sell: .optionSellSoft
        case .trade: .optionTradeSoft
        case .bid: .optionBidSoft
        }
    }
}
