import SwiftUI

/// An offer on one of my listings, opened from Activity's "Review offer".
struct ReceivedOfferRoute: Hashable {
    let offer: OfferSummary
}

/// The seller's review of one offer: Accept or Decline, then the chat where a public pickup is planned.
struct ReviewOfferView: View {
    @StateObject private var viewModel: OfferBoardViewModel
    @State private var chatRoute: ChatRoute?
    private let offerID: UUID
    private let services: AppServices

    init(offer: OfferSummary, services: AppServices) {
        _viewModel = StateObject(wrappedValue: OfferBoardViewModel(listing: offer.listing, offerService: services.offers))
        offerID = offer.id
        self.services = services
    }

    var body: some View {
        Group {
            if viewModel.loadState == .loading && viewModel.offers.isEmpty {
                ProgressView()
            } else {
                OfferDetailView(offerID: offerID, viewModel: viewModel, popsOnAccept: false)
            }
        }
        .task { await viewModel.load() }
        .fullScreenCover(item: acceptedOffer) { offer in
            AcceptedView(offer: offer, onOpenChat: { chatRoute = .offer(offer.id) })
        }
        .navigationDestination(item: $chatRoute) { route in
            ChatLoaderView(route: route, viewerID: viewModel.listing.listing.ownerID, services: services)
        }
    }

    private var acceptedOffer: Binding<OfferSummary?> {
        Binding(get: { viewModel.acceptedOffer }, set: { if $0 == nil { viewModel.dismissAccepted() } })
    }
}

/// Sam's seeded ottoman offer on Jordan's fridge; the screen loads the rest from the dummy backend.
@MainActor
private func previewReview() -> some View {
    let fridge = FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan))
    let offer = Offer(
        id: DummySeed.Offers.samOttomanOnFridge, listingID: fridge.id, bidderID: DummySeed.Cast.sam.id, kind: .offer,
        cashDollars: 0, itemIDs: [], note: "", status: .pending, createdAt: .now
    )
    return NavigationStack {
        ReviewOfferView(offer: OfferSummary(offer: offer, listing: fridge, bidder: UserSummary(DummySeed.Cast.sam), items: []), services: AppServices.dummy())
    }
}

#Preview("Light") { previewReview() }
#Preview("Dark") { previewReview().preferredColorScheme(.dark) }
#Preview("XXXL") { previewReview().dynamicTypeSize(.accessibility5) }
