import FirebaseAuth
import FirebaseFirestore
import Foundation

/// Trade matches on the viewer's campus. AI search needs a server to hold its model key, so it stays dummy-only.
// Auth and Firestore are documented as thread-safe but not marked Sendable.
struct FirebaseSearchService: SearchServiceProtocol, @unchecked Sendable {
    let auth: Auth
    let firestore: Firestore
    let campuses: FirebaseCampusService
    let feed: FirebaseFeedService
    let blocks: FirebaseBlockList

    func search(_ query: String) async throws -> SearchResponse {
        throw BackendError.notBuiltYet
    }

    func tradeMatches(for listingID: UUID) async throws -> [TradeMatch] {
        guard let uid = auth.currentUser?.uid else { throw FirebaseServiceError.notSignedIn }
        let item = try ListingDocument(await firestore.document("listings/\(listingID.uuidString)").getDocument())
        async let myCampusID = campuses.campusID()
        async let blockedUIDs = blocks.blockedUIDs()
        let (campusID, blocked) = try await (myCampusID, blockedUIDs)
        let now = Date.now
        let candidates = try await firestore.collection("listings")
            .whereField("campus_id", isEqualTo: campusID)
            .whereField("status", isEqualTo: ListingStatus.active.rawValue)
            .whereField("options", arrayContains: ExchangeOption.trade.rawValue)
            .getDocuments()
            .documents
            .map(ListingDocument.init)
            .filter { $0.ownerUID != uid && !blocked.contains($0.ownerUID) && !$0.listing.isExpired(now: now) }
        let ranked = TradeMatcher.rank(candidates, for: item.listing) { $0.listing }
        let feedListings = try await feed.feedListings(ranked.map(\.candidate))
        return ranked.compactMap { match in
            feedListings.first { $0.id == match.candidate.listing.id }.map { TradeMatch(listing: $0, reason: match.reason) }
        }
    }
}
