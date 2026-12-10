import Foundation

/// In-memory listings for previews and unit tests.
actor MockListingService: ListingServiceProtocol {
    private(set) var listings: [Listing]
    private(set) var uploadCount = 0
    private(set) var deletedPhotoPaths: [String] = []
    /// Uploaded photos are written to temporary files so dummy-data mode can show them.
    private var uploadedPhotoFiles: [String: URL] = [:]
    private var uploadError: Error?
    private var createError: Error?

    init(listings: [Listing] = [], uploadError: Error? = nil, createError: Error? = nil) {
        self.listings = listings
        self.uploadError = uploadError
        self.createError = createError
    }

    func setUploadError(_ error: Error?) {
        uploadError = error
    }

    func createListing(_ draft: ListingDraft) async throws -> Listing {
        if let createError { throw createError }
        let listing = Listing(draft: draft, ownerID: PreviewData.jordanID)
        listings.insert(listing, at: 0)
        return listing
    }

    func updateListing(_ draft: ListingDraft) async throws -> Listing {
        let listing = Listing(draft: draft, ownerID: PreviewData.jordanID)
        listings.removeAll { $0.id == listing.id }
        listings.insert(listing, at: 0)
        return listing
    }

    func myListings() async throws -> [Listing] {
        listings
    }

    func uploadPhoto(_ data: Data, listingID: UUID) async throws -> String {
        if let uploadError { throw uploadError }
        uploadCount += 1
        let fileName = "\(UUID().uuidString.lowercased()).jpg"
        let file = URL.temporaryDirectory.appending(path: fileName)
        try data.write(to: file)
        let path = "\(PreviewData.jordanID.uuidString.lowercased())/\(listingID.uuidString.lowercased())/\(fileName)"
        uploadedPhotoFiles[path] = file
        return path
    }

    func photoURLs(for storagePaths: [String]) async throws -> [String: URL] {
        uploadedPhotoFiles.filter { storagePaths.contains($0.key) }
    }

    func deletePhotos(paths: [String]) async throws {
        deletedPhotoPaths += paths
        for path in paths { uploadedPhotoFiles[path] = nil }
    }
}

actor MockCampusService: CampusServiceProtocol {
    func currentCampus() async throws -> Campus {
        PreviewData.northlake
    }
}

/// Returns photos untouched, for tests that don't care about image processing.
struct PassthroughImageProcessor: ImageProcessingServiceProtocol {
    func prepareForUpload(_ imageData: Data) async throws -> Data {
        imageData
    }
}

@MainActor
final class InMemoryListingDraftStore: ListingDraftStoreProtocol {
    private(set) var saved: ListingDraft?

    init(saved: ListingDraft? = nil) {
        self.saved = saved
    }

    func load(ownerID: UUID) -> ListingDraft? { saved }
    func save(_ draft: ListingDraft, ownerID: UUID) { saved = draft }
    func delete(ownerID: UUID) { saved = nil }
}
