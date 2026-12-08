import Foundation

extension Listing {
    /// What the server would store for a published draft. Used by the in-memory services.
    init(draft: ListingDraft, ownerID: UUID, campusID: UUID = PreviewData.campusID, createdAt: Date = .now) {
        self.init(
            id: draft.listingID,
            ownerID: ownerID,
            campusID: campusID,
            title: draft.title,
            description: draft.description,
            category: draft.category ?? .other,
            condition: draft.condition ?? .good,
            options: Array(draft.options),
            priceDollars: draft.priceDollars,
            bidDeadline: draft.bidDeadline,
            availableUntil: draft.availableUntil ?? .now,
            pickupAreaID: draft.pickupAreaID ?? PreviewData.northCampus.id,
            visibility: .campusOnly,
            status: .active,
            createdAt: createdAt,
            photos: draft.uploadedPhotoPath.map { [ListingPhoto(storagePath: $0, position: 0)] } ?? [],
            tradeInterests: draft.tradeInterests?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        )
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
