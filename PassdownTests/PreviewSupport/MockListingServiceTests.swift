import Foundation
import Testing
@testable import Passdown

struct MockListingServiceTests {
    @Test func uploadedPhotoIsServedBack() async throws {
        let service = MockListingService()
        let photo = Data("fake jpeg bytes".utf8)

        let path = try await service.uploadPhoto(photo, listingID: UUID())
        let urls = try await service.photoURLs(for: [path])

        let url = try #require(urls[path])
        #expect(try Data(contentsOf: url) == photo)
    }
}
