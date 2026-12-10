import Foundation

enum CreateListingStep: Int, CaseIterable, Codable, Sendable, Comparable {
    case photo = 1, item, details, options, deadlines

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var next: CreateListingStep? { CreateListingStep(rawValue: rawValue + 1) }
    var previous: CreateListingStep? { CreateListingStep(rawValue: rawValue - 1) }
}

/// A photo in the create flow: picked bytes until uploaded, or only a path for one already on an edited listing.
struct DraftPhoto: Codable, Sendable, Equatable, Identifiable {
    var id = UUID()
    var data: Data?
    var uploadedPath: String?
}

/// Everything the create flow collects. Saved locally on every step change so nothing is lost.
struct ListingDraft: Codable, Sendable, Equatable {
    static let maxPhotoCount = 20

    /// Generated up front so a retried publish reuses the same photo path and listing ID.
    var listingID = UUID()
    /// In display order; the first is the cover.
    var photos: [DraftPhoto] = []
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
    /// Uploads taken out of the draft, deleted once no listing can use them. Optional so older saved drafts still decode.
    var removedPhotoPaths: [String]?
    var step: CreateListingStep = .photo

    var hasPhoto: Bool {
        !photos.isEmpty
    }

    /// What the listing stores, numbered in draft order so the first photo is the cover.
    var uploadedPhotos: [ListingPhoto] {
        photos.compactMap(\.uploadedPath).enumerated().map { ListingPhoto(storagePath: $1, position: $0) }
    }
}

extension ListingDraft {
    /// Prefills the flow for editing an existing listing (its photos stay unless removed).
    init(editing listing: Listing) {
        listingID = listing.id
        photos = listing.photos.sorted { $0.position < $1.position }.map { DraftPhoto(uploadedPath: $0.storagePath) }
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
