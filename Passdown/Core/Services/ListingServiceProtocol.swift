import Foundation

protocol ListingServiceProtocol: Sendable {
    func createListing(_ draft: ListingDraft) async throws -> Listing
    func updateListing(_ draft: ListingDraft) async throws -> Listing
    func myListings() async throws -> [Listing]
    /// Uploads a processed JPEG and returns its storage path.
    func uploadPhoto(_ data: Data, listingID: UUID) async throws -> String
    /// Short-lived URLs for private listing photos, keyed by storage path.
    func photoURLs(for storagePaths: [String]) async throws -> [String: URL]
    /// Deletes uploads no listing uses: dropped from a saved edit, or left behind by a discarded draft.
    func deletePhotos(paths: [String]) async throws
}

protocol CampusServiceProtocol: Sendable {
    /// The signed-in user's campus with its pickup areas.
    func currentCampus() async throws -> Campus
}
