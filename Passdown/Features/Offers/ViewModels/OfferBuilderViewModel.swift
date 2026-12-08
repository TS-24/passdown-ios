import Combine
import Foundation
import OSLog

/// What the review step shows: the offered items plus cash.
struct OfferEquation: Equatable {
    let items: [Listing]
    let cashDollars: Int
}

/// Builds a mixed item-and-cash offer from the bidder's own active listings.
@MainActor
final class OfferBuilderViewModel: ObservableObject {
    enum ItemsState: Equatable {
        case loading, available, failed
        /// No listings to offer, but this listing takes cash on its own.
        case noneCashOnly
        /// No listings to offer, and this listing needs an item.
        case noneBlocked
    }

    @Published private(set) var eligibleItems: [Listing] = []
    @Published private(set) var itemPhotoURLs: [String: URL] = [:]
    @Published private(set) var itemsState: ItemsState = .loading
    @Published var selectedItemIDs: Set<UUID>
    @Published var cashText = ""
    @Published var note = ""
    @Published private(set) var isSubmitting = false
    @Published private(set) var submitError: OfferError?
    @Published private(set) var sentOffer: OfferSummary?

    let listing: FeedListing
    let bidderID: UUID
    let bidderRole: Profile.Role
    private let offerService: OfferServiceProtocol
    private let listingService: ListingServiceProtocol
    private let now: () -> Date
    private var bidderListings: [Listing] = []

    init(
        listing: FeedListing,
        bidderID: UUID,
        bidderRole: Profile.Role = .student,
        offerService: OfferServiceProtocol,
        listingService: ListingServiceProtocol,
        preselectedItemIDs: Set<UUID> = [],
        now: @escaping () -> Date = Date.init
    ) {
        self.listing = listing
        self.bidderID = bidderID
        self.bidderRole = bidderRole
        self.offerService = offerService
        self.listingService = listingService
        self.selectedItemIDs = preselectedItemIDs
        self.now = now
    }

    var contentRules: OfferContentRules {
        OfferRules.allowedContents(for: listing.listing, bidderRole: bidderRole, now: now())
    }

    /// Whole dollars typed so far; anything that isn't a number counts as no cash.
    var cashDollars: Int {
        Int(cashText.filter(\.isNumber)) ?? 0
    }

    var selectedItems: [Listing] {
        eligibleItems.filter { selectedItemIDs.contains($0.id) }
    }

    var equation: OfferEquation {
        OfferEquation(items: selectedItems, cashDollars: cashDollars)
    }

    var draft: OfferDraft {
        OfferDraft(
            listingID: listing.id,
            kind: .offer,
            cashDollars: cashDollars,
            itemIDs: selectedItems.map(\.id),
            note: note.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    var validationErrors: [OfferValidationError] {
        OfferRules.validate(draft, listing: listing.listing, bidderID: bidderID, bidderRole: bidderRole, bidderListings: bidderListings, now: now())
    }

    var canReview: Bool {
        itemsState != .loading && validationErrors.isEmpty
    }

    func toggle(_ item: Listing) {
        if selectedItemIDs.contains(item.id) {
            selectedItemIDs.remove(item.id)
        } else {
            selectedItemIDs.insert(item.id)
        }
    }

    func load() async {
        do {
            bidderListings = try await listingService.myListings()
        } catch {
            Logger.network.error("Loading items to offer failed: \(error.localizedDescription, privacy: .private)")
            itemsState = .failed
            return
        }
        eligibleItems = contentRules.allowsItems ? bidderListings.filter { $0.status == .active && !$0.isExpired(now: now()) } : []
        selectedItemIDs.formIntersection(eligibleItems.map(\.id))
        itemsState = resolvedItemsState(hasItems: !eligibleItems.isEmpty)
        await loadPhotoURLs()
    }

    func submit() async {
        guard canReview, !isSubmitting else { return }
        isSubmitting = true
        defer { isSubmitting = false }
        submitError = nil
        do {
            sentOffer = try await offerService.submitOffer(draft)
        } catch let error as OfferError {
            submitError = error
        } catch {
            Logger.network.error("Sending the offer failed: \(error.localizedDescription, privacy: .private)")
            submitError = .invalid([])
        }
    }

    private func resolvedItemsState(hasItems: Bool) -> ItemsState {
        if hasItems { return .available }
        return contentRules.allowsCashOnly ? .noneCashOnly : .noneBlocked
    }

    /// Thumbnails are optional, so a failure here only logs.
    private func loadPhotoURLs() async {
        let paths = eligibleItems.compactMap(\.coverPhotoPath)
        guard !paths.isEmpty else { return }
        do {
            itemPhotoURLs = try await listingService.photoURLs(for: paths)
        } catch {
            Logger.network.error("Loading item photos failed: \(error.localizedDescription, privacy: .private)")
        }
    }
}
