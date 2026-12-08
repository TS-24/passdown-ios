import Combine
import Foundation
import OSLog

@MainActor
final class MyListingsViewModel: ObservableObject {
    enum Segment: Hashable, CaseIterable {
        case active, completed
    }

    enum LoadState: Equatable {
        case loading, loaded, failed
    }

    private static let secondsPerDay: TimeInterval = 86_400

    @Published var segment: Segment = .active
    @Published private(set) var listings: [Listing] = []
    @Published private(set) var photoURLs: [String: URL] = [:]
    @Published private(set) var loadState: LoadState = .loading
    /// The accepted offer on each of my reserved listings, keyed by listing.
    @Published private(set) var acceptedOffers: [UUID: OfferSummary] = [:]
    @Published private(set) var pendingCounts: [UUID: Int] = [:]
    /// My listings that went out as items in someone else's accepted trade.
    @Published private(set) var tradedItemIDs: Set<UUID> = []
    @Published private(set) var passedDownResult: PassedDownResult?
    /// The exchange just marked Passed Down, so the result screen can offer to rate it.
    @Published private(set) var exchangeJustCompleted: OfferSummary?
    @Published private(set) var completionError: OfferError?

    private let listingService: ListingServiceProtocol
    private let offerService: OfferServiceProtocol
    private let now: () -> Date

    init(listingService: ListingServiceProtocol, offerService: OfferServiceProtocol, now: @escaping () -> Date = Date.init) {
        self.listingService = listingService
        self.offerService = offerService
        self.now = now
    }

    /// My listing is reserved by an offer I accepted, so only I can confirm the exchange happened.
    func needsCompletion(_ listing: Listing) -> Bool {
        listing.status == .reserved && acceptedOffers[listing.id] != nil
    }

    func acceptedOffer(for listing: Listing) -> OfferSummary? {
        acceptedOffers[listing.id]
    }

    func isTraded(_ listing: Listing) -> Bool {
        listing.status == .passedDown && tradedItemIDs.contains(listing.id)
    }

    func pendingCount(for listing: Listing) -> Int {
        pendingCounts[listing.id] ?? 0
    }

    func markPassedDown(_ listing: Listing) async {
        completionError = nil
        do {
            exchangeJustCompleted = acceptedOffers[listing.id]
            passedDownResult = try await offerService.markPassedDown(listingID: listing.id)
            await load()
        } catch let error as OfferError {
            completionError = error
        } catch {
            Logger.network.error("Marking Passed Down failed: \(error.localizedDescription, privacy: .private)")
            completionError = .notReserved
        }
    }

    func dismissPassedDownResult() {
        passedDownResult = nil
    }

    /// Listings still in play, including reserved ones and expired ones waiting to be relisted.
    var activeListings: [Listing] {
        listings.filter { $0.status == .active || $0.status == .reserved }
    }

    var completedListings: [Listing] {
        listings.filter { $0.status == .passedDown }
    }

    func isExpired(_ listing: Listing) -> Bool {
        listing.status == .active && listing.isExpired(now: now())
    }

    /// Whole days until "available until", rounding a partial day up so the last day reads "1 day left".
    func daysLeft(for listing: Listing) -> Int {
        let remaining = listing.availableUntil.timeIntervalSince(now())
        return max(0, Int((remaining / Self.secondsPerDay).rounded(.up)))
    }

    func photoURL(for listing: Listing) -> URL? {
        listing.coverPhotoPath.flatMap { photoURLs[$0] }
    }

    func load() async {
        if listings.isEmpty { loadState = .loading }
        do {
            listings = try await listingService.myListings()
            loadState = .loaded
        } catch {
            Logger.network.error("Loading my listings failed: \(error.localizedDescription, privacy: .private)")
            loadState = .failed
            return
        }
        await loadOfferContext()
        await loadPhotoURLs()
    }

    /// Offer counts, accepted trades, and traded items enrich the rows; without them the list still works.
    private func loadOfferContext() async {
        do {
            async let received = offerService.receivedOffersByListing()
            async let sent = offerService.sentOffers()
            let (receivedListings, sentOffers) = try await (received, sent)
            pendingCounts = Dictionary(uniqueKeysWithValues: receivedListings.map { ($0.id, $0.pendingCount) })
            let accepted = try await acceptedOffersOnMyListings(receivedListings)
            acceptedOffers = Dictionary(uniqueKeysWithValues: accepted.map { ($0.listing.id, $0) })
            tradedItemIDs = Set(sentOffers.filter { $0.offer.status == .accepted }.flatMap(\.offer.itemIDs))
        } catch {
            Logger.network.error("Loading offer details for my listings failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    private func acceptedOffersOnMyListings(_ received: [ReceivedListing]) async throws -> [OfferSummary] {
        var accepted: [OfferSummary] = []
        for listing in received where listing.listing.listing.status != .active {
            if let offer = try await offerService.offers(forListing: listing.id).first(where: { $0.offer.status == .accepted }) {
                accepted.append(offer)
            }
        }
        return accepted
    }

    /// Thumbnails are optional, so a failure here only logs.
    private func loadPhotoURLs() async {
        let paths = listings.compactMap(\.coverPhotoPath)
        guard !paths.isEmpty else { return }
        do {
            photoURLs = try await listingService.photoURLs(for: paths)
        } catch {
            Logger.network.error("Loading listing photos failed: \(error.localizedDescription, privacy: .private)")
        }
    }
}
