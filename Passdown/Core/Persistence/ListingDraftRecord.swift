import Foundation
import SwiftData

/// One unfinished listing per user, kept on device only.
@Model
final class ListingDraftRecord {
    @Attribute(.unique) var ownerID: UUID
    var payload: Data
    @Attribute(.externalStorage) var photoData: Data?
    var updatedAt: Date

    init(ownerID: UUID, payload: Data, photoData: Data?, updatedAt: Date) {
        self.ownerID = ownerID
        self.payload = payload
        self.photoData = photoData
        self.updatedAt = updatedAt
    }
}
