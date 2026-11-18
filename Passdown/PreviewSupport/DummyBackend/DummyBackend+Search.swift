import Foundation

/// Search and trade matches over what the caller is allowed to see (visibility, blocks), never their own listings.
extension DummyBackend: SearchServiceProtocol {
    func search(_ query: String) async throws -> SearchResponse {
        let viewer = try requireCurrentUser()
        let now = Date.now
        let intent = DummySearchEngine.parse(query, campus: campus)
        let results = searchableListings(excluding: viewer.id, now: now)
            .filter { DummySearchEngine.matches($0, intent: intent) }
            .sorted { lhs, rhs in
                let (left, right) = (DummySearchEngine.score(lhs, intent: intent), DummySearchEngine.score(rhs, intent: intent))
                return left != right ? left > right : lhs.createdAt > rhs.createdAt
            }
            .compactMap { listing in
                feedListing(listing).map { SearchResult(listing: $0, reason: DummySearchEngine.reason(for: listing, intent: intent, campus: campus, now: now)) }
            }
        return SearchResponse(query: query, intent: intent, results: results, isKeywordFallback: false)
    }

    func tradeMatches(for listingID: UUID) async throws -> [TradeMatch] {
        let owner = try requireCurrentUser()
        guard let item = listings.first(where: { $0.id == listingID && $0.ownerID == owner.id }) else { throw DummyBackendError.notFound }
        return searchableListings(excluding: owner.id, now: .now)
            .filter { $0.options.contains(.trade) }
            .compactMap { candidate in
                guard let reason = DummySearchEngine.tradeReason(item: item, candidate: candidate), let listing = feedListing(candidate) else { return nil }
                return TradeMatch(listing: listing, reason: reason)
            }
            .sorted { lhs, rhs in lhs.reason.hasPrefix(String(localized: "Seller accepts")) && !rhs.reason.hasPrefix(String(localized: "Seller accepts")) }
    }

    private func searchableListings(excluding viewerID: UUID, now: Date) -> [Listing] {
        listings.filter { listing in
            listing.status == .active && !listing.isExpired(now: now) && listing.ownerID != viewerID && isVisible(listing) && !isBlocked(listing.ownerID)
        }
    }
}
