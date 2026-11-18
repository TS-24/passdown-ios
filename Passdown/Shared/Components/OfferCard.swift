import SwiftUI

/// One offer on the Offer Board. Every card shows the same comparison fields so offers line up.
struct OfferCard: View {
    let offer: OfferSummary
    var isAvailable = true

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(spacing: Spacing.xs) {
                AvatarView(initials: offer.bidder.initials)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: offer.bidder.displayName).font(.passdownHeadline)
                    VerificationBadge(level: offer.bidder.verification)
                }
                Spacer(minLength: Spacing.xs)
                Image(systemName: "chevron.right")
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
                    .accessibilityHidden(true)
            }
            HStack(spacing: Spacing.sm) {
                if let item = offer.items.first {
                    ListingThumbnail(url: item.coverPhotoURL, category: item.listing.category, tint: item.listing.sortedOptions.first ?? .free, cornerRadius: Radius.sm)
                        .frame(width: Size.offerThumbnailWidth, height: Size.offerThumbnailHeight)
                }
                Text(verbatim: offer.contentText)
                    .font(.passdownTitle2)
                    .foregroundStyle(Color.ink)
            }
            ComparisonRow(offer: offer)
            if !isAvailable {
                TagBadge("Trade item unavailable", systemImage: "exclamationmark.triangle", tone: .neutral)
            }
        }
        .padding(Spacing.md)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
        .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Color.line, lineWidth: Size.hairline) }
        .opacity(isAvailable ? 1 : Opacity.muted)
        .accessibilityElement(children: .combine)
    }
}

private struct ComparisonRow: View {
    let offer: OfferSummary

    var body: some View {
        HStack(alignment: .top) {
            field("Condition") {
                if let condition = offer.items.first?.listing.condition {
                    Text(condition.displayName)
                } else {
                    Text(verbatim: "—").accessibilityLabel(Text("none"))
                }
            }
            field("Cash") { Text(offer.offer.cashDollars, format: .dollars) }
            field("Rating") { Text(verbatim: offer.bidder.rating.ratingText) }
        }
        .padding(Spacing.xs)
        .background(Color.neutralSoft, in: RoundedRectangle(cornerRadius: Radius.sm))
    }

    private func field(_ label: LocalizedStringResource, @ViewBuilder value: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(label)
                .font(.passdownBadge)
                .textCase(.uppercase)
                .foregroundStyle(Color.muted)
            value()
                .font(.passdownSubheadlineEmphasized)
                .foregroundStyle(Color.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Status pill for an offer, worded from the bidder's side.
struct OfferStatusBadge: View {
    let status: OfferStatus

    var body: some View {
        switch status {
        case .pending: TagBadge("Pending", systemImage: "clock", tone: .deadline)
        case .accepted: TagBadge("Accepted", systemImage: "checkmark", tone: .brand)
        case .closed: TagBadge("Listing closed", tone: .neutral)
        case .declined: TagBadge("Declined", tone: .neutral)
        case .withdrawn: TagBadge("Withdrawn", tone: .neutral)
        case .unavailable: TagBadge("Item unavailable", tone: .neutral)
        }
    }
}

/// A compact listing: thumbnail, title, and one line of context.
struct ListingSummaryRow: View {
    let item: FeedListing
    let subtitle: Text

    var body: some View {
        HStack(spacing: Spacing.sm) {
            ListingThumbnail(url: item.coverPhotoURL, category: item.listing.category, tint: item.listing.sortedOptions.first ?? .free)
                .frame(width: Size.thumbnail, height: Size.thumbnail)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: item.listing.title)
                    .font(.passdownHeadline)
                    .foregroundStyle(Color.ink)
                subtitle
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.xs)
        .background(Color.neutralSoft, in: RoundedRectangle(cornerRadius: Radius.md))
        .accessibilityElement(children: .combine)
    }
}

private struct OfferCardGallery: View {
    var body: some View {
        let fridge = FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan))
        let lamp = FeedListing(listing: PreviewData.bins, seller: UserSummary(PreviewData.ava))
        let mixed = OfferSummary(
            offer: Offer(id: UUID(), listingID: fridge.id, bidderID: PreviewData.ava.id, kind: .offer, cashDollars: 10, itemIDs: [lamp.id], note: "", status: .pending, createdAt: .now),
            listing: fridge, bidder: UserSummary(PreviewData.ava), items: [lamp]
        )
        ScrollView {
            VStack(spacing: Spacing.sm) {
                OfferCard(offer: mixed)
                OfferCard(offer: mixed, isAvailable: false)
                ListingSummaryRow(item: fridge, subtitle: Text("Jordan M. · bids close tomorrow"))
                HStack { OfferStatusBadge(status: .pending); OfferStatusBadge(status: .accepted); OfferStatusBadge(status: .closed) }
            }
            .padding(Spacing.md)
        }
        .background(Color.canvas)
    }
}

#Preview("Light") { OfferCardGallery() }
#Preview("Dark") { OfferCardGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { OfferCardGallery().dynamicTypeSize(.accessibility5) }
