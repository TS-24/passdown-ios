import FirebaseFirestore
import Foundation

/// Discover's feed: the signed-in student's campus's active listings, newest first.
// Firestore is documented as thread-safe but not marked Sendable.
struct FirebaseFeedService: FeedServiceProtocol, @unchecked Sendable {
    let firestore: Firestore
    let campuses: FirebaseCampusService
    let profiles: FirebaseProfileService
    let listings: FirebaseListingService
    let blocks: FirebaseBlockList

    /// Firestore can't search text or combine these filters with the newest-first order, so each
    /// batch is filtered on device and more are fetched until the page is full.
    func feed(_ request: FeedRequest) async throws -> FeedPage {
        async let myCampusID = campuses.campusID()
        async let blockedUIDs = blocks.blockedUIDs()
        let (campusID, blocked) = try await (myCampusID, blockedUIDs)
        let now = Date.now
        var matching: [ListingDocument] = []
        var cursor = request.cursor
        var isExhausted = false
        while matching.count < request.limit, !isExhausted {
            let batch = try await activeListings(campusID: campusID, after: cursor, limit: request.limit)
            isExhausted = batch.count < request.limit
            cursor = batch.last?.cursor
            matching += batch.filter { !$0.listing.isExpired(now: now) && !blocked.contains($0.ownerUID) && request.matches($0.listing) }
        }
        let page = Array(matching.prefix(request.limit))
        let hasMore = !isExhausted || matching.count > page.count
        return FeedPage(items: try await feedListings(page), nextCursor: hasMore ? page.last?.cursor : nil)
    }

    func listing(id: UUID) async throws -> FeedListing {
        let snapshot = try await firestore.document("listings/\(id.uuidString)").getDocument()
        guard let item = try await feedListings([ListingDocument(snapshot)]).first else {
            throw FirebaseServiceError.missingProfile
        }
        return item
    }

    private func activeListings(campusID: String, after cursor: FeedCursor?, limit: Int) async throws -> [ListingDocument] {
        var query = firestore.collection("listings")
            .whereField("campus_id", isEqualTo: campusID)
            .whereField("status", isEqualTo: ListingStatus.active.rawValue)
            .order(by: "created_at", descending: true)
            .order(by: FieldPath.documentID(), descending: true)
            .limit(to: limit)
        if let cursor {
            query = query.start(after: [Self.timestamp(cursor.createdAt), cursor.id.uuidString])
        }
        return try await query.getDocuments().documents.map(ListingDocument.init)
    }

    /// Adds each listing's seller and cover photo. A listing whose seller has no profile is left out.
    func feedListings(_ documents: [ListingDocument]) async throws -> [FeedListing] {
        async let photoURLs = listings.photoURLs(for: documents.compactMap(\.listing.coverPhotoPath))
        let sellers = try await sellers(uids: Set(documents.map(\.ownerUID)))
        let coverPhotoURLs = try await photoURLs
        return documents.compactMap { document in
            guard let seller = sellers[document.ownerUID] else { return nil }
            let coverPhotoURL = document.listing.coverPhotoPath.flatMap { coverPhotoURLs[$0] }
            return FeedListing(listing: document.listing, seller: seller, coverPhotoURL: coverPhotoURL)
        }
    }

    private func sellers(uids: Set<String>) async throws -> [String: UserSummary] {
        try await withThrowingTaskGroup(of: (String, Profile?).self) { group in
            for uid in uids {
                group.addTask { (uid, try await profiles.profile(uid: uid)) }
            }
            var sellers: [String: UserSummary] = [:]
            for try await (uid, profile) in group {
                sellers[uid] = profile.map { UserSummary($0) }
            }
            return sellers
        }
    }

    /// Firestore keeps microseconds, and a Date round-trip can drift just past one, which would
    /// start the next page before the last listing shown and repeat it.
    private static func timestamp(_ date: Date) -> Timestamp {
        let microseconds = Int64((date.timeIntervalSince1970 * 1_000_000).rounded())
        let (seconds, remainder) = microseconds.quotientAndRemainder(dividingBy: 1_000_000)
        return Timestamp(seconds: seconds, nanoseconds: Int32(remainder) * 1_000)
    }
}

/// A listing with the owner's Firebase uid, which the app's UUID owner ID can't be mapped back to.
struct ListingDocument: Sendable {
    let listing: Listing
    let ownerUID: String

    init(_ snapshot: DocumentSnapshot) throws {
        guard let ownerUID = snapshot.get("owner_id") as? String else { throw FirebaseServiceError.malformedDocument }
        self.ownerUID = ownerUID
        listing = try FirebaseListingService.listing(from: snapshot)
    }

    var cursor: FeedCursor {
        FeedCursor(createdAt: listing.createdAt, id: listing.id)
    }
}
