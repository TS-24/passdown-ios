import Foundation

protocol FeedServiceProtocol: Sendable {
    /// Visible, active, unexpired listings, newest first.
    func feed(_ request: FeedRequest) async throws -> FeedPage
    func listing(id: UUID) async throws -> FeedListing
}

protocol PublicProfileServiceProtocol: Sendable {
    func publicProfile(userID: UUID) async throws -> PublicProfile
}
