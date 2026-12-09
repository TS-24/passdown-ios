import SwiftUI

/// "What could this trade for?": trade-friendly listings that fit my item, each opening an offer with it preselected.
struct TradeMatchesView: View {
    @StateObject private var viewModel: TradeMatchesViewModel
    private let viewerID: UUID
    private let viewerRole: Profile.Role
    private let services: AppServices
    @State private var offerTarget: FeedListing?

    init(viewModel: @autoclosure @escaping () -> TradeMatchesViewModel, viewerID: UUID, viewerRole: Profile.Role, services: AppServices) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.viewerID = viewerID
        self.viewerRole = viewerRole
        self.services = services
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                ListingSummaryRow(item: viewModel.item, subtitle: Text("Using your"))
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("What could this trade for?")
                        .passdownTitleStyle()
                        .accessibilityAddTraits(.isHeader)
                    Text("Possibilities, not guaranteed acceptance. Only trade-friendly listings you can see are shown.")
                        .font(.passdownSubheadline)
                        .foregroundStyle(Color.muted)
                }
                matches
                NoticeCard(kind: .info, message: "Private searches are never shown. Match reasons use listing details only.")
            }
            .padding(Spacing.md)
        }
        .background(Color.canvas)
        .navigationTitle(Text("Trade possibilities"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await viewModel.load() }
        .fullScreenCover(item: $offerTarget) { target in
            OfferBuilderView(
                viewModel: OfferBuilderViewModel(
                    listing: target, bidderID: viewerID, bidderRole: viewerRole,
                    offerService: services.offers, listingService: services.listing,
                    preselectedItemIDs: [viewModel.item.id]
                ),
                onSent: { _ in }
            )
        }
    }

    @ViewBuilder
    private var matches: some View {
        switch viewModel.state {
        case .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .failed(.notBuiltYet):
            StateView(
                kind: .empty, title: "Trade matches aren't built yet",
                message: "Finding trades for your item hasn't been connected to the server yet.",
                systemImage: "hammer"
            )
        case .failed:
            StateView(kind: .error, title: "Couldn't find matches", message: "Check your connection and try again.", actionTitle: "Retry") {
                Task { await viewModel.load() }
            }
        case .loaded(let matches) where matches.isEmpty:
            StateView(kind: .empty, title: "No trade matches yet", message: "When someone lists something that fits, it shows up here.", systemImage: "arrow.left.arrow.right")
        case .loaded(let matches):
            ForEach(matches) { match in
                Button { offerTarget = match.listing } label: { TradeMatchRow(match: match, itemTitle: viewModel.item.listing.title) }
                    .buttonStyle(.plain)
            }
        }
    }
}

private struct TradeMatchRow: View {
    let match: TradeMatch
    let itemTitle: String

    var body: some View {
        HStack(spacing: Spacing.sm) {
            ListingThumbnail(url: match.listing.coverPhotoURL, category: match.listing.listing.category, tint: .trade)
                .frame(width: Size.thumbnail, height: Size.thumbnail)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                TagBadge("Trade-friendly", tone: .option(.trade))
                Text(verbatim: match.listing.listing.title).font(.passdownHeadline).foregroundStyle(Color.ink)
                Label { Text(verbatim: match.reason) } icon: { Image(systemName: "sparkles") }
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
                Text("Make offer with \(itemTitle) selected")
                    .font(.passdownSubheadlineEmphasized)
                    .foregroundStyle(Color.brand)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(Color.muted).accessibilityHidden(true)
        }
        .padding(Spacing.md)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
        .accessibilityElement(children: .combine)
    }
}

@MainActor
private func previewMatches() -> some View {
    NavigationStack {
        TradeMatchesView(
            viewModel: TradeMatchesViewModel(item: FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan)), searchService: DummyBackend()),
            viewerID: PreviewData.jordan.id,
            viewerRole: .student,
            services: AppServices.dummy()
        )
    }
}

#Preview("Light") { previewMatches() }
#Preview("Dark") { previewMatches().preferredColorScheme(.dark) }
#Preview("XXXL") { previewMatches().dynamicTypeSize(.accessibility5) }
