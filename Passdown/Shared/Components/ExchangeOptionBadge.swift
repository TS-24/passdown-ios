import SwiftUI

/// How-to-get badge. Sell shows its asking price ("$30") when one is known.
struct ExchangeOptionBadge: View {
    let option: ExchangeOption
    var priceDollars: Int?

    var body: some View {
        TagBadge(label, tone: .option(option))
            .accessibilityLabel(accessibilityLabel)
    }

    private var label: Text {
        guard option == .sell, let priceDollars else { return Text(option.displayName) }
        return Text(priceDollars, format: .dollars)
    }

    private var accessibilityLabel: Text {
        guard option == .sell, let priceDollars else { return Text(option.displayName) }
        return Text("Sell for \(priceDollars.formatted(.dollars))")
    }
}

private struct ExchangeOptionBadgeGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            FlowLayout {
                ForEach(ExchangeOption.allCases, id: \.self) { option in
                    ExchangeOptionBadge(option: option)
                }
            }
            FlowLayout {
                ExchangeOptionBadge(option: .sell, priceDollars: 30)
                ExchangeOptionBadge(option: .trade)
                ExchangeOptionBadge(option: .bid)
            }
        }
        .padding(Spacing.md)
    }
}

#Preview("Light") { ExchangeOptionBadgeGallery() }
#Preview("Dark") { ExchangeOptionBadgeGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { ExchangeOptionBadgeGallery().dynamicTypeSize(.accessibility5) }
