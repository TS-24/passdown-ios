import SwiftUI

/// A Discover feed card: who's passing what down, its photo, and how to get it.
struct ListingCard: View {
    let item: FeedListing
    let deadlineFormatter: DeadlineFormatter
    var now: Date = .now

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            ListingCardHeader(seller: item.seller, createdAt: item.listing.createdAt)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("\(item.seller.firstName) is passing down")
                    .font(.passdownSubheadline)
                    .foregroundStyle(Color.muted)
                Text(verbatim: item.listing.title)
                    .font(.passdownTitle2)
                    .foregroundStyle(Color.ink)
                PriceText(price: item.listing.priceState)
            }
            // Large text wraps instead of truncating.
            .fixedSize(horizontal: false, vertical: true)
            ListingCardPhoto(url: item.coverPhotoURL, category: item.listing.category, tint: tint)
            CardDeadlines(listing: item.listing, formatter: deadlineFormatter, now: now)
            badges
            ListingCardFooter(primaryLabel: primaryLabel, footnote: responseText)
        }
        .padding(Spacing.md)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.lg))
        .contentShape(RoundedRectangle(cornerRadius: Radius.lg))
        .accessibilityElement(children: .combine)
    }

    private var tint: ExchangeOption {
        item.listing.sortedOptions.first ?? .free
    }

    private var badges: some View {
        FlowLayout {
            ForEach(item.listing.sortedOptions, id: \.self) { option in
                ExchangeOptionBadge(option: option, priceDollars: item.listing.priceDollars)
            }
            TagBadge(item.listing.condition.displayName, tone: .neutral)
        }
    }

    /// "4 offers" or, for a free-only listing, "2 claims".
    private var responseText: Text? {
        let count = item.responseCount
        guard count > 0 else { return nil }
        return item.listing.options == [.free] ? Text("^[\(count) claim](inflect: true)") : Text("^[\(count) offer](inflect: true)")
    }

    private var primaryLabel: LocalizedStringResource {
        item.listing.options == [.free] ? "Claim free" : "View listing"
    }
}

/// The pickup deadline, plus when bidding closes if that comes first. Both are labeled, so the two times can't be confused.
private struct CardDeadlines: View {
    let listing: Listing
    let formatter: DeadlineFormatter
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Label {
                Text(verbatim: formatter.pickupBy(listing.availableUntil, now: now))
            } icon: {
                Image(systemName: "clock")
            }
            if formatter.isUrgent(listing.availableUntil, now: now) {
                PickupCountdown(deadline: listing.availableUntil, formatter: formatter)
            }
            if let biddingLine = formatter.biddingLine(for: listing, now: now) {
                Label {
                    Text(verbatim: biddingLine)
                } icon: {
                    Image(systemName: "hammer")
                }
            }
        }
        .font(.passdownSubheadlineEmphasized)
        .foregroundStyle(formatter.isUrgent(listing.availableUntil, now: now) ? Color.deadline : Color.ink)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A live "Closes in 2:14:07" for listings in their last day, ticking once a second.
private struct PickupCountdown: View {
    private static let tick: TimeInterval = 1

    let deadline: Date
    let formatter: DeadlineFormatter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: Self.tick)) { context in
            if let clock = formatter.countdown(until: deadline, now: context.date) {
                Label {
                    Text(verbatim: clock)
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                        .animation(reduceMotion ? nil : .default, value: clock)
                } icon: {
                    Image(systemName: "timer")
                }
                .accessibilityLabel(Text(verbatim: formatter.spokenCountdown(until: deadline, now: context.date) ?? clock))
            }
        }
    }
}

private struct ListingCardHeader: View {
    let seller: UserSummary
    let createdAt: Date

    var body: some View {
        HStack(spacing: Spacing.xs) {
            AvatarView(initials: seller.initials)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: seller.displayName)
                    .font(.passdownSubheadlineEmphasized)
                    .foregroundStyle(Color.ink)
                Text("\(Text(seller.verification.shortTitle)) · \(createdAt.formatted(.relative(presentation: .numeric, unitsStyle: .narrow)))")
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct ListingCardPhoto: View {
    let url: URL?
    let category: ListingCategory
    let tint: ExchangeOption

    private static let tiltDegrees: Double = -1.5

    var body: some View {
        RoundedRectangle(cornerRadius: Radius.md)
            .fill(tint.tint)
            .overlay {
                photo
                    .clipShape(RoundedRectangle(cornerRadius: Radius.sm))
                    .rotationEffect(.degrees(Self.tiltDegrees))
                    .padding(Spacing.sm)
            }
            .aspectRatio(Size.feedPhotoAspectRatio, contentMode: .fit)
            .accessibilityHidden(true)
    }

    private var photo: some View {
        Rectangle()
            .fill(tint.softTint)
            .overlay {
                Image(systemName: category.systemImage)
                    .font(.passdownDisplay)
                    .foregroundStyle(tint.tint)
            }
            .overlay {
                if let url {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color.clear
                    }
                }
            }
    }
}

private struct ListingCardFooter: View {
    let primaryLabel: LocalizedStringResource
    let footnote: Text?

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Text(primaryLabel)
                .font(.passdownSubheadlineEmphasized)
                .foregroundStyle(Color.surface)
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: Size.minTapTarget)
                .background(Color.ink, in: Capsule())
            Spacer(minLength: Spacing.xs)
            if let footnote {
                Label { footnote } icon: { Image(systemName: "bubble.left") }
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension VerificationLevel {
    /// The sentence-case line under a name on feed cards.
    var shortTitle: LocalizedStringResource {
        switch self {
        case .student: "Verified student"
        case .community: "Verified community member"
        case .unverified: "Not verified"
        }
    }
}

private struct ListingCardGallery: View {
    private let formatter = DeadlineFormatter(timeZone: PreviewData.northlake.timeZone)

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.sm) {
                ListingCard(item: FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan), responseCount: 4), deadlineFormatter: formatter)
                ListingCard(item: FeedListing(listing: PreviewData.bins, seller: UserSummary(PreviewData.ava)), deadlineFormatter: formatter)
            }
            .padding(Spacing.md)
        }
        .background(Color.canvas)
    }
}

#Preview("Light") { ListingCardGallery() }
#Preview("Dark") { ListingCardGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { ListingCardGallery().dynamicTypeSize(.accessibility5) }
