import SwiftUI

/// The "offer equation": items and cash side by side, joined by + (an offer) or ↔ (an accepted trade).
struct OfferEquationView: View {
    enum Term: Identifiable {
        case item(FeedListing)
        case cash(Int)

        var id: String {
            switch self {
            case .item(let item): item.id.uuidString
            case .cash: "cash"
            }
        }
    }

    enum Joiner {
        case plus, swap
    }

    let terms: [Term]
    var joiner: Joiner = .plus

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.xs) { termViews }
            VStack(spacing: Spacing.xs) { termViews }
        }
        .padding(Spacing.sm)
        .background(Color.brandSoft, in: RoundedRectangle(cornerRadius: Radius.lg))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var termViews: some View {
        ForEach(Array(terms.enumerated()), id: \.element.id) { index, term in
            if index > 0 {
                joinerView
            }
            switch term {
            case .item(let item): EquationItemTile(item: item)
            case .cash(let dollars): EquationCashTile(dollars: dollars)
            }
        }
    }

    private var joinerView: some View {
        // The text variation selector keeps ↔ from rendering as an emoji.
        Text(verbatim: joiner == .plus ? "+" : "\u{2194}\u{FE0E}")
            .font(.passdownTitle2)
            .foregroundStyle(Color.brand)
            .accessibilityLabel(joiner == .plus ? Text("plus") : Text("for"))
    }
}

private struct EquationItemTile: View {
    let item: FeedListing

    @ScaledMetric(relativeTo: .body) private var photoHeight: CGFloat = 82

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            ListingThumbnail(url: item.coverPhotoURL, category: item.listing.category, tint: item.listing.sortedOptions.first ?? .free, cornerRadius: Radius.sm)
                .frame(height: photoHeight)
            Text(verbatim: item.listing.title)
                .font(.passdownSubheadlineEmphasized)
                .foregroundStyle(Color.ink)
                .lineLimit(2)
            Text(item.listing.condition.displayName)
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
        }
        .padding(Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
    }
}

private struct EquationCashTile: View {
    let dollars: Int

    var body: some View {
        VStack(spacing: Spacing.xxs) {
            Text(dollars, format: .dollars)
                .font(.passdownCashLarge)
                .foregroundStyle(Color.ink)
            Text("in person")
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
        }
        .padding(Spacing.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
    }
}

extension OfferSummary {
    /// The offer's items followed by its cash, if any.
    var equationTerms: [OfferEquationView.Term] {
        items.map { .item($0) } + (offer.cashDollars > 0 ? [.cash(offer.cashDollars)] : [])
    }
}

private struct OfferEquationGallery: View {
    var body: some View {
        let lamp = FeedListing(listing: PreviewData.bins, seller: UserSummary(PreviewData.ava))
        let fridge = FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan))
        VStack(spacing: Spacing.md) {
            OfferEquationView(terms: [.item(lamp), .cash(10)])
            OfferEquationView(terms: [.cash(25)])
            OfferEquationView(terms: [.item(fridge), .item(lamp)], joiner: .swap)
        }
        .padding(Spacing.md)
    }
}

#Preview("Light") { OfferEquationGallery() }
#Preview("Dark") { OfferEquationGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { ScrollView { OfferEquationGallery() }.dynamicTypeSize(.accessibility5) }
