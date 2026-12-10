import Foundation
import Testing
@testable import Passdown

struct ListingPhotoOrderTests {
    @Test func photosFollowTheirPositionNotTheirStoredOrder() {
        var listing = PreviewData.fridge
        listing.photos = [
            ListingPhoto(storagePath: "photos/c", position: 2),
            ListingPhoto(storagePath: "photos/a", position: 0),
            ListingPhoto(storagePath: "photos/b", position: 1),
        ]

        #expect(listing.orderedPhotoPaths == ["photos/a", "photos/b", "photos/c"])
        #expect(listing.coverPhotoPath == "photos/a")
    }
}
