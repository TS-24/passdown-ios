import FirebaseAuth
import FirebaseFirestore
import Foundation

/// Saved Discover searches, owner only. With no server watching new listings, the list counts new
/// matches itself each time it loads.
// Auth and Firestore are documented as thread-safe but not marked Sendable.
struct FirebaseSavedSearchService: SavedSearchServiceProtocol, @unchecked Sendable {
    let auth: Auth
    let firestore: Firestore
    let campuses: FirebaseCampusService
    let blocks: FirebaseBlockList

    func savedSearches() async throws -> [SavedSearch] {
        let uid = try signedInUID()
        let documents = try await collection.whereField("user_id", isEqualTo: uid).getDocuments().documents
        var searches = try documents.map { try Self.savedSearch(from: $0, uid: uid) }
        guard let since = searches.map(\.lastCheckedAt).min() else { return [] }
        let posted = try await listings(postedAfter: since, notBy: uid)
        // Checked through the newest listing seen rather than this device's clock, which can run ahead of the server's.
        guard let checkedThrough = posted.map(\.listing.createdAt).max() else { return Self.newestFirst(searches) }
        let blocked = try await blocks.blockedUIDs()
        let now = Date.now
        let candidates = posted.filter { !blocked.contains($0.ownerUID) && !$0.listing.isExpired(now: now) }
        let batch = firestore.batch()
        for index in searches.indices where searches[index].lastCheckedAt < checkedThrough {
            let search = searches[index]
            searches[index].newMatchCount += candidates.count { $0.listing.createdAt > search.lastCheckedAt && search.request.matches($0.listing) }
            searches[index].lastCheckedAt = checkedThrough
            batch.updateData(
                ["new_match_count": searches[index].newMatchCount, "last_checked_at": Timestamp(date: checkedThrough)],
                forDocument: collection.document(search.id.uuidString)
            )
        }
        try await batch.commit()
        return Self.newestFirst(searches)
    }

    func saveSearch(_ request: FeedRequest) async throws -> SavedSearch {
        let uid = try signedInUID()
        let id = UUID()
        let now = Date.now
        try await collection.document(id.uuidString).setData([
            "user_id": uid,
            "query": request.query,
            "filters": try Firestore.Encoder().encode(request.filters),
            "new_match_count": 0,
            "created_at": FieldValue.serverTimestamp(),
            "last_checked_at": Timestamp(date: now),
        ])
        return SavedSearch(
            id: id, userID: UUID(firebaseUID: uid), query: request.query, filters: request.filters,
            newMatchCount: 0, createdAt: now, lastCheckedAt: now
        )
    }

    func deleteSavedSearch(id: UUID) async throws {
        try await collection.document(id.uuidString).delete()
    }

    func markSeen(id: UUID) async throws {
        try await collection.document(id.uuidString).updateData(["new_match_count": 0])
    }

    /// Firebase deletes only a recent sign-in, so this signs in again with the password first. The
    /// sign-in goes last, so an account that fails partway can simply try again.
    func deleteAccount(password: String) async throws {
        guard let user = auth.currentUser, let email = user.email else { throw FirebaseServiceError.notSignedIn }
        do {
            try await user.reauthenticate(with: EmailAuthProvider.credential(withEmail: email, password: password))
        } catch {
            throw FirebaseAuthService.mapped(error)
        }
        try await closeWhatsOpen(uid: user.uid)
        try await clearName(uid: user.uid)
        try await user.delete()
    }

    /// Withdraws my active listings and pending offers, closes pending offers on my listings, and
    /// deletes my saved searches and unused invites. Exchanges already agreed stay, for the other person.
    private func closeWhatsOpen(uid: String) async throws {
        let pending = OfferStatus.pending.rawValue
        let listings = try await firestore.collection("listings")
            .whereField("owner_id", isEqualTo: uid).whereField("status", isEqualTo: ListingStatus.active.rawValue)
            .getDocuments().documents
        let offersToMe = try await firestore.collection("offers")
            .whereField("seller_id", isEqualTo: uid).whereField("status", isEqualTo: pending)
            .getDocuments().documents
        let myOffers = try await firestore.collection("offers")
            .whereField("bidder_id", isEqualTo: uid).whereField("status", isEqualTo: pending)
            .getDocuments().documents
        let searches = try await collection.whereField("user_id", isEqualTo: uid).getDocuments().documents
        let unusedInvites = try await firestore.collection("invites").whereField("inviter_id", isEqualTo: uid)
            .getDocuments().documents
            .filter { $0.get("redeemed_by") == nil }

        let statusChanges = listings.map { ($0.reference, ListingStatus.withdrawn.rawValue) }
            + offersToMe.map { ($0.reference, OfferStatus.closed.rawValue) }
            + myOffers.map { ($0.reference, OfferStatus.withdrawn.rawValue) }
        try await commitInBatches(statusChanges) { batch, change in batch.updateData(["status": change.1], forDocument: change.0) }
        try await commitInBatches((searches + unusedInvites).map(\.reference)) { batch, document in batch.deleteDocument(document) }
    }

    /// The rules accept only this name on a deleted profile, and only once, so a retry skips it.
    private func clearName(uid: String) async throws {
        let profile = firestore.document("profiles/\(uid)")
        guard try await profile.getDocument(source: .server).get("deleted_at") == nil else { return }
        try await profile.updateData([
            "first_name": "Former",
            "last_initial": "M",
            "class_year": NSNull(),
            "deleted_at": FieldValue.serverTimestamp(),
        ])
    }

    /// A batch holds at most 500 writes.
    private func commitInBatches<Item>(_ items: [Item], _ write: (WriteBatch, Item) -> Void) async throws {
        let batchLimit = 500
        for start in stride(from: 0, to: items.count, by: batchLimit) {
            let batch = firestore.batch()
            items[start..<min(start + batchLimit, items.count)].forEach { write(batch, $0) }
            try await batch.commit()
        }
    }

    /// Newest first, as the feed orders them, so the composite index the feed uses serves this too.
    private func listings(postedAfter date: Date, notBy uid: String) async throws -> [ListingDocument] {
        try await campuses.listingScope().apply(to: firestore.collection("listings"))
            .whereField("status", isEqualTo: ListingStatus.active.rawValue)
            .whereField("created_at", isGreaterThan: Timestamp(date: date))
            .order(by: "created_at", descending: true)
            .getDocuments()
            .documents
            .map(ListingDocument.init)
            .filter { $0.ownerUID != uid }
    }

    private static func savedSearch(from snapshot: DocumentSnapshot, uid: String) throws -> SavedSearch {
        try snapshot.decoded(as: SavedSearch.self, replacing: ["id": snapshot.documentID, "user_id": UUID(firebaseUID: uid).uuidString])
    }

    private static func newestFirst(_ searches: [SavedSearch]) -> [SavedSearch] {
        searches.sorted { $0.createdAt > $1.createdAt }
    }

    private func signedInUID() throws -> String {
        guard let uid = auth.currentUser?.uid else { throw FirebaseServiceError.notSignedIn }
        return uid
    }

    private var collection: CollectionReference { firestore.collection("saved_searches") }
}
