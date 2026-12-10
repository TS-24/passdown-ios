import Combine
import Foundation
import OSLog

/// One listing's detail: its facts, deadline copy, and which actions this viewer gets.
@MainActor
final class ListingDetailViewModel: ObservableObject {
    @Published private(set) var item: FeedListing
    @Published private(set) var campus: Campus?
    /// Starts with the feed's cover; `refresh()` brings the rest.
    @Published private(set) var photoURLs: [URL]
    /// The viewer's own pending or accepted offer, claim, or buy request on this listing.
    @Published private(set) var myOffer: OfferSummary?
    @Published private(set) var isSendingRequest = false
    @Published private(set) var requestError: OfferError?

    let viewerID: UUID
    let viewerRole: Profile.Role
    private let feedService: FeedServiceProtocol
    private let offerService: OfferServiceProtocol
    private let campusService: CampusServiceProtocol
    private let listingService: ListingServiceProtocol
    private let now: () -> Date

    init(
        item: FeedListing,
        viewerID: UUID,
        viewerRole: Profile.Role = .student,
        campus: Campus? = nil,
        feedService: FeedServiceProtocol,
        offerService: OfferServiceProtocol,
        campusService: CampusServiceProtocol,
        listingService: ListingServiceProtocol,
        now: @escaping () -> Date = Date.init
    ) {
        self.item = item
        self.viewerID = viewerID
        self.viewerRole = viewerRole
        self.campus = campus
        self.feedService = feedService
        self.offerService = offerService
        self.campusService = campusService
        self.listingService = listingService
        photoURLs = item.coverPhotoURL.map { [$0] } ?? []
        self.now = now
    }

    var listing: Listing { item.listing }

    var actionSet: ListingActionSet {
        ListingActions.actions(for: listing, viewerID: viewerID, viewerRole: viewerRole, now: now())
    }

    var deadlineFormatter: DeadlineFormatter {
        DeadlineFormatter(timeZone: campus?.timeZone ?? .current)
    }

    var currentDate: Date { now() }

    var pickupAreaName: String? {
        campus?.area(withID: listing.pickupAreaID)?.name
    }

    var showsPaymentNotice: Bool {
        listing.options.contains(.sell) || listing.options.contains(.bid)
    }

    var isUrgent: Bool {
        deadlineFormatter.isUrgent(listing.availableUntil, now: now())
    }

    /// The panel's second line: bidding close, or the reminder that claims need the seller's OK.
    var deadlineDetail: String? {
        if let biddingLine = deadlineFormatter.biddingLine(for: listing, now: now()) {
            return biddingLine
        }
        if listing.options.contains(.free) {
            return String(localized: "Claim requests need \(item.seller.firstName)'s confirmation.")
        }
        return nil
    }

    /// Claims need the seller's Accept, like any offer (plan M7).
    func claim() async {
        await sendRequest(OfferDraft(listingID: listing.id, kind: .claim))
    }

    /// A buy request at the asking price, also confirmed by the seller.
    func requestToBuy() async {
        guard let price = listing.priceDollars else { return }
        await sendRequest(OfferDraft(listingID: listing.id, kind: .buy, cashDollars: price))
    }

    func didSendOffer(_ offer: OfferSummary) {
        myOffer = offer
    }

    func withdrawListing() async {
        do {
            try await offerService.withdrawListing(id: listing.id)
            await refresh()
        } catch {
            Logger.network.error("Withdrawing the listing failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    /// Picks up changes made elsewhere (a new offer, a reservation) when the screen reappears.
    func refresh() async {
        await loadPhotos()
        do {
            item = try await feedService.listing(id: listing.id)
            if campus == nil {
                campus = try await campusService.currentCampus()
            }
            guard listing.ownerID != viewerID else { return }
            myOffer = try await offerService.offers(forListing: listing.id)
                .first { $0.offer.bidderID == viewerID && [.pending, .accepted].contains($0.offer.status) }
        } catch {
            Logger.network.error("Refreshing the listing failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    /// Once per screen: live photos are downloaded from Firestore.
    private func loadPhotos() async {
        let paths = listing.orderedPhotoPaths
        guard photoURLs.count < paths.count else { return }
        do {
            let urls = try await listingService.photoURLs(for: paths)
            photoURLs = paths.compactMap { urls[$0] }
        } catch {
            Logger.network.error("Loading the listing's photos failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    private func sendRequest(_ draft: OfferDraft) async {
        guard !isSendingRequest else { return }
        isSendingRequest = true
        defer { isSendingRequest = false }
        requestError = nil
        do {
            myOffer = try await offerService.submitOffer(draft)
        } catch let error as OfferError {
            requestError = error
        } catch {
            Logger.network.error("Sending a request failed: \(error.localizedDescription, privacy: .private)")
            requestError = .invalid([])
        }
    }
}
