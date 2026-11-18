import SwiftUI

/// A listing's price state in its option's color: "$40", "Free", "Trade only", or "Open to bids".
struct PriceText: View {
    let price: ListingPrice
    var font: Font = .passdownHeadline

    var body: some View {
        Text(verbatim: price.text)
            .font(font)
            .foregroundStyle(price.option.tint)
            .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: Text {
        switch price {
        case .asking(let dollars): Text("Price \(dollars.formatted(.dollars))")
        case .free, .openToBids, .tradeOnly: Text(verbatim: price.text)
        }
    }
}

private struct PriceTextGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            PriceText(price: .asking(40))
            PriceText(price: .free)
            PriceText(price: .tradeOnly)
            PriceText(price: .openToBids)
        }
        .padding(Spacing.md)
    }
}

#Preview("Light") { PriceTextGallery() }
#Preview("Dark") { PriceTextGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { PriceTextGallery().dynamicTypeSize(.accessibility5) }
