import SwiftUI

/// A row for one of your own listings or offers: thumbnail, title, badges, and a status line.
struct StatusListRow<Badges: View>: View {
    let title: Text
    let detail: Text
    let thumbnail: ListingThumbnail
    var isMuted = false
    @ViewBuilder let badges: () -> Badges

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            // Not dimmed: a faded icon fails contrast, and the badge and muted title already mark the row.
            thumbnail
                .frame(width: Size.thumbnail, height: Size.thumbnail)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                title
                    .font(.passdownHeadline)
                    .foregroundStyle(isMuted ? Color.muted : Color.ink)
                FlowLayout(spacing: Spacing.xxs) { badges() }
                detail
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Spacing.xxs)
        .accessibilityElement(children: .combine)
    }
}

private struct StatusListRowGallery: View {
    var body: some View {
        List {
            StatusListRow(
                title: Text(verbatim: "Mini fridge, 3.1 cu ft"),
                detail: Text("0 offers · Available until May 9"),
                thumbnail: ListingThumbnail(url: nil, category: .appliances, tint: .sell)
            ) {
                TagBadge("Active", tone: .brand)
                ExchangeOptionBadge(option: .sell, priceDollars: 30)
                ExchangeOptionBadge(option: .trade)
                ExchangeOptionBadge(option: .bid)
            }
            StatusListRow(
                title: Text(verbatim: "Desk lamp"),
                detail: Text("Reserved for a trade"),
                thumbnail: ListingThumbnail(url: nil, category: .decor, tint: .trade)
            ) {
                TagBadge("Pending trade", systemImage: "clock", tone: .deadline)
            }
            StatusListRow(
                title: Text(verbatim: "Old rug"),
                detail: Text("Ended May 2"),
                thumbnail: ListingThumbnail(url: nil, category: .decor),
                isMuted: true
            ) {
                TagBadge("Expired", tone: .neutral)
            }
        }
    }
}

#Preview("Light") { StatusListRowGallery() }
#Preview("Dark") { StatusListRowGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { StatusListRowGallery().dynamicTypeSize(.accessibility5) }
