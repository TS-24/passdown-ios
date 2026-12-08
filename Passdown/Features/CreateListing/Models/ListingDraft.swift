import Foundation

enum CreateListingStep: Int, CaseIterable, Codable, Sendable, Comparable {
    case photo = 1, item, details, options, deadlines

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var next: CreateListingStep? { CreateListingStep(rawValue: rawValue + 1) }
    var previous: CreateListingStep? { CreateListingStep(rawValue: rawValue - 1) }
}

/// Everything the create flow collects. Saved locally on every step change so nothing is lost.
struct ListingDraft: Codable, Sendable, Equatable {
    /// Generated up front so a retried publish reuses the same photo path and listing ID.
    var listingID = UUID()
    var isEditingExistingListing = false
    var photoData: Data?
    var uploadedPhotoPath: String?
    var title = ""
    var category: ListingCategory?
    var pickupAreaID: UUID?
    var condition: ItemCondition?
    var description = ""
    var options: Set<ExchangeOption> = []
    var priceDollars: Int?
    var bidDeadline: Date?
    var availableUntil: Date?
    /// Optional so drafts saved before visibility existed still decode; nil means Campus Only.
    var visibility: ListingVisibility?
    var tradeInterests: String?
    var step: CreateListingStep = .photo

    var hasPhoto: Bool {
        photoData != nil || uploadedPhotoPath != nil
    }
}

extension ListingDraft {
    /// Prefills the flow for editing an existing listing (the photo stays unless replaced).
    init(editing listing: Listing) {
        listingID = listing.id
        isEditingExistingListing = true
        uploadedPhotoPath = listing.coverPhotoPath
        title = listing.title
        category = listing.category
        pickupAreaID = listing.pickupAreaID
        condition = listing.condition
        description = listing.description
        options = Set(listing.options)
        priceDollars = listing.priceDollars
        bidDeadline = listing.bidDeadline
        availableUntil = listing.availableUntil
        visibility = listing.visibility
        tradeInterests = listing.tradeInterests
    }
}
