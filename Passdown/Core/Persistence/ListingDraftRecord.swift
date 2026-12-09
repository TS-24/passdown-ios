import Foundation
import SwiftData

/// One unfinished listing per user, kept on device only.
@Model
final class ListingDraftRecord {
    @Attribute(.unique) var ownerID: UUID
    var payload: Data
    @Relationship(deleteRule: .cascade) var photos: [ListingDraftPhotoRecord] = []
    var updatedAt: Date

    init(ownerID: UUID, payload: Data, updatedAt: Date) {
        self.ownerID = ownerID
        self.payload = payload
        self.updatedAt = updatedAt
    }
}

/// A draft photo's bytes, one record each so saving a draft rewrites only the photos that changed.
@Model
final class ListingDraftPhotoRecord {
    var photoID: UUID
    @Attribute(.externalStorage) var data: Data

    init(photoID: UUID, data: Data) {
        self.photoID = photoID
        self.data = data
    }
}
