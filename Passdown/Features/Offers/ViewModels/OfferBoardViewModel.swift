import Combine
import Foundation
import OSLog

/// The seller-only comparison of every offer on one listing.
@MainActor
final class OfferBoardViewModel: ObservableObject {
    enum LoadState: Equatable {
        case loading, loaded, failed
    }

    @Published private(set) var offers: [OfferSummary] = []
    @Published private(set) var loadState: LoadState = .loading
    @Published private(set) var actionError: OfferError?
    @Published private(set) var acceptedOffer: OfferSummary?
    @Published private(set) var listing: FeedListing

    private let offerService: OfferServiceProtocol

    init(listing: FeedListing, offerService: OfferServiceProtocol) {
        self.listing = listing
        self.offerService = offerService
    }

    /// Newest first. Every card shows the same comparison fields; nothing is ranked (Q6).
    var pendingOffers: [OfferSummary] {
        offers.filter { $0.offer.status == .pending }.sorted { $0.offer.createdAt > $1.offer.createdAt }
    }

    func canAccept(_ offer: OfferSummary) -> Bool {
        offer.offer.status == .pending && !offer.hasUnavailableItem && listing.listing.status == .active
    }

    func load() async {
        if offers.isEmpty { loadState = .loading }
        do {
            offers = try await offerService.offers(forListing: listing.id)
            loadState = .loaded
        } catch {
            Logger.network.error("Loading the offer board failed: \(error.localizedDescription, privacy: .private)")
            loadState = .failed
        }
    }

    func accept(_ offer: OfferSummary) async {
        guard canAccept(offer) else { return }
        actionError = nil
        do {
            let accepted = try await offerService.acceptOffer(id: offer.id)
            acceptedOffer = accepted
            listing = accepted.listing
            await load()
        } catch let error as OfferError {
            actionError = error
            await load()
        } catch {
            Logger.network.error("Accepting an offer failed: \(error.localizedDescription, privacy: .private)")
            actionError = .itemUnavailable
        }
    }

    func decline(_ offer: OfferSummary) async {
        actionError = nil
        do {
            try await offerService.declineOffer(id: offer.id)
            offers.removeAll { $0.id == offer.id }
        } catch {
            Logger.network.error("Declining an offer failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    func dismissActionError() {
        actionError = nil
    }

    func dismissAccepted() {
        acceptedOffer = nil
    }
}
