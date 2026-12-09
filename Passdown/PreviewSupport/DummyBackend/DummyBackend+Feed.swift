import Foundation

extension DummyBackend: FeedServiceProtocol {
    func feed(_ request: FeedRequest) async throws -> FeedPage {
        let now = Date.now
        let matching = listings
            .filter { $0.status == .active && !$0.isExpired(now: now) && isVisible($0) && !isBlocked($0.ownerID) }
            .filter { request.matches($0) }
            .sorted(by: Self.isNewer)
        let remaining = request.cursor.map { cursor in matching.filter { Self.isNewer(cursor, than: $0) } } ?? matching
        let page = Array(remaining.prefix(request.limit))
        let nextCursor = remaining.count > page.count ? page.last.map { FeedCursor(createdAt: $0.createdAt, id: $0.id) } : nil
        return FeedPage(items: page.compactMap(feedListing), nextCursor: nextCursor)
    }

    func listing(id: UUID) async throws -> FeedListing {
        guard let listing = listings.first(where: { $0.id == id }), isVisible(listing), !isBlocked(listing.ownerID), let item = feedListing(listing) else {
            throw DummyBackendError.notFound
        }
        return item
    }

    /// Newest first, with the ID breaking ties so keyset pages never skip or repeat a listing.
    private static func isNewer(_ lhs: Listing, _ rhs: Listing) -> Bool {
        isNewer(FeedCursor(createdAt: lhs.createdAt, id: lhs.id), than: rhs)
    }

    private static func isNewer(_ cursor: FeedCursor, than listing: Listing) -> Bool {
        if cursor.createdAt != listing.createdAt { return cursor.createdAt > listing.createdAt }
        return cursor.id.uuidString > listing.id.uuidString
    }
}

extension DummyBackend: PublicProfileServiceProtocol {
    func publicProfile(userID: UUID) async throws -> PublicProfile {
        guard !deletedUserIDs.contains(userID), let user = summary(of: userID) else { throw DummyBackendError.notFound }
        let passedDown = listings.filter { $0.ownerID == userID && $0.status == .passedDown }.count
        let rating = averageRating(for: userID)
        return PublicProfile(
            user: user, campusName: campus.name, exchangeCount: exchangeCount(for: userID), passedDownCount: passedDown,
            rating: rating.average, ratingCount: rating.count
        )
    }
}
