import SwiftUI

/// A pushed Offer Board for one of my listings.
struct OfferBoardRoute: Hashable {
    let listing: FeedListing
}

/// One offer opened from the Offer Board (seller side).
private struct BoardOfferRoute: Hashable {
    let offerID: UUID
}

/// Seller-only comparison of every offer, claim, and buy request on one listing.
struct OfferBoardView: View {
    @StateObject private var viewModel: OfferBoardViewModel
    private let services: AppServices
    @State private var chatRoute: ChatRoute?

    init(viewModel: @autoclosure @escaping () -> OfferBoardViewModel, services: AppServices) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.services = services
    }

    var body: some View {
        OfferBoardContent(viewModel: viewModel)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.canvas)
            .navigationTitle(Text("Offer Board"))
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: BoardOfferRoute.self) { route in
                OfferDetailView(offerID: route.offerID, viewModel: viewModel)
            }
            .fullScreenCover(item: acceptedOffer) { offer in
                AcceptedView(offer: offer, onOpenChat: { chatRoute = .offer(offer.id) })
            }
            .navigationDestination(item: $chatRoute) { route in
                ChatLoaderView(route: route, viewerID: viewModel.listing.listing.ownerID, services: services)
            }
            .task { await viewModel.load() }
            .refreshable { await viewModel.load() }
    }

    private var acceptedOffer: Binding<OfferSummary?> {
        Binding(get: { viewModel.acceptedOffer }, set: { if $0 == nil { viewModel.dismissAccepted() } })
    }
}

private struct OfferBoardContent: View {
    @ObservedObject var viewModel: OfferBoardViewModel

    var body: some View {
        switch viewModel.loadState {
        case .loading where viewModel.offers.isEmpty:
            ProgressView()
        case .failed where viewModel.offers.isEmpty:
            StateView(kind: .error, title: "Couldn't load offers", message: "Check your connection and try again.", actionTitle: "Retry") {
                Task { await viewModel.load() }
            }
        default:
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.sm) {
                    BoardHeader(listing: viewModel.listing, count: viewModel.pendingOffers.count)
                    if let accepted = viewModel.offers.first(where: { $0.offer.status == .accepted }) {
                        NoticeCard(kind: .info, title: "Offer accepted", message: "You accepted \(accepted.bidder.displayName)'s offer. The listing is reserved.")
                    }
                    if viewModel.pendingOffers.isEmpty {
                        StateView(kind: .empty, title: "No offers yet", message: "Offers, claims, and buy requests show up here.", systemImage: "tray")
                    } else {
                        CompareLabel()
                        ForEach(viewModel.pendingOffers) { offer in
                            NavigationLink(value: BoardOfferRoute(offerID: offer.id)) {
                                OfferCard(offer: offer, isAvailable: !offer.hasUnavailableItem)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(Spacing.md)
            }
        }
    }
}

private struct BoardHeader: View {
    let listing: FeedListing
    let count: Int

    var body: some View {
        HStack(spacing: Spacing.sm) {
            ListingThumbnail(url: listing.coverPhotoURL, category: listing.listing.category, tint: listing.listing.sortedOptions.first ?? .free)
                .frame(width: Size.thumbnail, height: Size.thumbnail)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("^[\(count) offer](inflect: true) for")
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
                Text(verbatim: listing.listing.title).font(.passdownHeadline)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, Spacing.sm)
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityElement(children: .combine)
    }
}

private struct CompareLabel: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text("Compare offers")
                .font(.passdownTitle2)
                .accessibilityAddTraits(.isHeader)
            Text("Highest cash doesn't automatically win.")
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
        }
        .padding(.top, Spacing.xs)
    }
}

#Preview("Light") {
    let backend = DummyBackend()
    NavigationStack {
        OfferBoardView(
            viewModel: OfferBoardViewModel(listing: FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan)), offerService: backend),
            services: AppServices.dummy()
        )
    }
}

#Preview("Dark") {
    let backend = DummyBackend()
    NavigationStack {
        OfferBoardView(
            viewModel: OfferBoardViewModel(listing: FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan)), offerService: backend),
            services: AppServices.dummy()
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("XXXL") {
    let backend = DummyBackend()
    NavigationStack {
        OfferBoardView(
            viewModel: OfferBoardViewModel(listing: FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan)), offerService: backend),
            services: AppServices.dummy()
        )
    }
    .dynamicTypeSize(.accessibility5)
}
