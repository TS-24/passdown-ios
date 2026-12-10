import FirebaseAuth
import FirebaseFirestore
import Foundation
import OSLog

/// Offers, claims, and buy requests. Each write is one batch shaped exactly as the security rules
/// check it, since there's no server to run accept or Passed Down.
// Auth and Firestore are documented as thread-safe but not marked Sendable.
struct FirebaseOfferService: OfferServiceProtocol, @unchecked Sendable {
    let auth: Auth
    let firestore: Firestore
    let profiles: FirebaseProfileService
    let listings: FirebaseListingService
    let feed: FirebaseFeedService
    let publicProfiles: FirebasePublicProfileService
    let blocks: FirebaseBlockList

    /// Passed Down leaves the chat open a week for loose ends.
    private static let chatReadOnlyDelay: TimeInterval = 7 * 86_400

    func submitOffer(_ draft: OfferDraft) async throws -> OfferSummary {
        let uid = try signedInUID()
        guard let bidder = try await profiles.profile(uid: uid) else { throw FirebaseServiceError.missingProfile }
        let listingSnapshot = try await listingDocument(draft.listingID).getDocument()
        let listing = try ListingDocument(listingSnapshot)
        guard let campusID = listingSnapshot.get("campus_id") as? String else { throw FirebaseServiceError.malformedDocument }
        let errors = OfferRules.validate(
            draft, listing: listing.listing, bidderID: bidder.id, bidderRole: bidder.role,
            bidderListings: try await listings.myListings(), now: .now
        )
        guard errors.isEmpty else { throw OfferError.invalid(errors) }
        let pending = try await offersCollection
            .whereField("bidder_id", isEqualTo: uid)
            .whereField("listing_id", isEqualTo: draft.listingID.uuidString)
            .whereField("status", isEqualTo: OfferStatus.pending.rawValue)
            .limit(to: 1)
            .getDocuments()
        guard pending.isEmpty else { throw OfferError.alreadyPending }

        let offerID = UUID()
        try await offerDocument(offerID).setData([
            "id": offerID.uuidString,
            "listing_id": draft.listingID.uuidString,
            "seller_id": listing.ownerUID,
            "bidder_id": uid,
            "campus_id": campusID,
            "kind": draft.kind.rawValue,
            "cash_dollars": draft.cashDollars,
            "item_ids": draft.itemIDs.map(\.uuidString),
            "note": draft.note,
            "status": OfferStatus.pending.rawValue,
            "created_at": FieldValue.serverTimestamp(),
        ])
        return try await requiredSummary(ofOffer: offerID)
    }

    /// One batch: the offer accepted, its listing and items reserved, its chat opened, and the
    /// listing's other pending offers closed.
    func acceptOffer(id: UUID) async throws -> OfferSummary {
        let uid = try signedInUID()
        let snapshot = try await offerDocument(id).getDocument()
        let offer = try Self.offer(from: snapshot)
        guard snapshot.get("seller_id") as? String == uid, let bidderUID = snapshot.get("bidder_id") as? String else {
            throw FirebaseServiceError.malformedDocument
        }
        guard try await ListingDocument(listingDocument(offer.listingID).getDocument()).listing.status == .active else {
            throw OfferError.alreadyAccepted
        }
        guard offer.status == .pending, try await itemsAreActive(offer.itemIDs) else { throw OfferError.itemUnavailable }
        let others = try await offersCollection
            .whereField("seller_id", isEqualTo: uid)
            .whereField("listing_id", isEqualTo: offer.listingID.uuidString)
            .whereField("status", isEqualTo: OfferStatus.pending.rawValue)
            .getDocuments()

        let batch = firestore.batch()
        batch.updateData(["status": OfferStatus.accepted.rawValue], forDocument: offerDocument(id))
        for listingID in [offer.listingID] + offer.itemIDs {
            batch.updateData(["status": ListingStatus.reserved.rawValue, "accepted_offer_id": id.uuidString], forDocument: listingDocument(listingID))
        }
        batch.setData([
            "id": id.uuidString,
            "offer_id": id.uuidString,
            "listing_id": offer.listingID.uuidString,
            "participant_ids": [uid, bidderUID],
            "updated_at": FieldValue.serverTimestamp(),
        ], forDocument: chatDocument(id))
        for other in others.documents where other.documentID != id.uuidString {
            batch.updateData(["status": OfferStatus.closed.rawValue], forDocument: other.reference)
        }
        try await batch.commit()
        return try await requiredSummary(ofOffer: id)
    }

    func declineOffer(id: UUID) async throws {
        try await settlePendingOffer(id: id, as: .declined)
    }

    func withdrawOffer(id: UUID) async throws {
        try await settlePendingOffer(id: id, as: .withdrawn)
    }

    /// One batch: the listing withdrawn, the offers on it closed, and my offers that used it as an item withdrawn.
    func withdrawListing(id: UUID) async throws {
        let uid = try signedInUID()
        let offersOnIt = try await offersCollection
            .whereField("seller_id", isEqualTo: uid)
            .whereField("listing_id", isEqualTo: id.uuidString)
            .whereField("status", isEqualTo: OfferStatus.pending.rawValue)
            .getDocuments()
        let offersUsingIt = try await offersCollection
            .whereField("bidder_id", isEqualTo: uid)
            .whereField("item_ids", arrayContains: id.uuidString)
            .whereField("status", isEqualTo: OfferStatus.pending.rawValue)
            .getDocuments()

        let batch = firestore.batch()
        batch.updateData(["status": ListingStatus.withdrawn.rawValue], forDocument: listingDocument(id))
        for offer in offersOnIt.documents {
            batch.updateData(["status": OfferStatus.closed.rawValue], forDocument: offer.reference)
        }
        for offer in offersUsingIt.documents {
            batch.updateData(["status": OfferStatus.withdrawn.rawValue], forDocument: offer.reference)
        }
        try await batch.commit()
    }

    func sentOffers() async throws -> [OfferSummary] {
        try await summaries(of: offersCollection.whereField("bidder_id", isEqualTo: signedInUID()))
    }

    func receivedOffersByListing() async throws -> [ReceivedListing] {
        let received = try await receivedOffers()
        let byListing = Dictionary(grouping: received, by: \.listing.id)
        return byListing.values
            .compactMap { offers in
                offers.first.map { ReceivedListing(listing: $0.listing, pendingCount: offers.count(where: { $0.offer.status == .pending })) }
            }
            .sorted { $0.listing.listing.createdAt > $1.listing.listing.createdAt }
    }

    func receivedOffers() async throws -> [OfferSummary] {
        try await summaries(of: offersCollection.whereField("seller_id", isEqualTo: signedInUID()))
    }

    /// The owner sees every offer on their listing; anyone else sees only their own, as the rules allow.
    func offers(forListing listingID: UUID) async throws -> [OfferSummary] {
        let uid = try signedInUID()
        let ownerUID = try await ListingDocument(listingDocument(listingID).getDocument()).ownerUID
        return try await summaries(of: offersCollection
            .whereField(ownerUID == uid ? "seller_id" : "bidder_id", isEqualTo: uid)
            .whereField("listing_id", isEqualTo: listingID.uuidString))
    }

    /// One batch: the listing and the items traded for it passed down, the chat closing in a week,
    /// and the exchange recorded for both profiles to count.
    func markPassedDown(listingID: UUID) async throws -> PassedDownResult {
        let uid = try signedInUID()
        let listingSnapshot = try await listingDocument(listingID).getDocument()
        let listing = try ListingDocument(listingSnapshot)
        guard listing.ownerUID == uid else { throw FirebaseServiceError.malformedDocument }
        guard listing.listing.status == .reserved, let offerID = listingSnapshot.get("accepted_offer_id") as? String,
              let offerUUID = UUID(uuidString: offerID) else {
            throw OfferError.notReserved
        }
        let offerSnapshot = try await offerDocument(offerUUID).getDocument()
        let offer = try Self.offer(from: offerSnapshot)
        var titles = [listing.listing.title]
        for itemID in offer.itemIDs {
            titles.append(try await ListingDocument(listingDocument(itemID).getDocument()).listing.title)
        }
        guard let campusID = listingSnapshot.get("campus_id") as? String,
              let bidderUID = offerSnapshot.get("bidder_id") as? String else {
            throw FirebaseServiceError.malformedDocument
        }

        let batch = firestore.batch()
        for closedID in [listingID] + offer.itemIDs {
            batch.updateData(["status": ListingStatus.passedDown.rawValue], forDocument: listingDocument(closedID))
        }
        batch.updateData(["read_only_after": Timestamp(date: .now.addingTimeInterval(Self.chatReadOnlyDelay))], forDocument: chatDocument(offerUUID))
        batch.setData([
            "id": offerID,
            "offer_id": offerID,
            "listing_id": listingID.uuidString,
            "seller_id": uid,
            "bidder_id": bidderUID,
            "campus_id": campusID,
            "created_at": FieldValue.serverTimestamp(),
        ], forDocument: firestore.document("exchanges/\(offerID)"))
        try await batch.commit()
        return PassedDownResult(closedTitles: titles, exchangeCount: try await publicProfiles.exchangeCount(uid: uid, campusID: campusID))
    }

    /// The offer with its listing, bidder, and items, or nil once the viewer can't read its listing
    /// (a withdrawn listing is its owner's alone).
    func summary(ofOffer id: UUID) async throws -> OfferSummary? {
        try await summary(of: offerDocument(id).getDocument())
    }

    private func requiredSummary(ofOffer id: UUID) async throws -> OfferSummary {
        guard let summary = try await summary(ofOffer: id) else { throw FirebaseServiceError.malformedDocument }
        return summary
    }

    private func summary(of snapshot: DocumentSnapshot) async throws -> OfferSummary? {
        let offer = try Self.offer(from: snapshot)
        guard let bidderUID = snapshot.get("bidder_id") as? String else { throw FirebaseServiceError.malformedDocument }
        guard let listing = try await readableListing(offer.listingID) else {
            Logger.network.notice("Skipping an offer whose listing is no longer visible")
            return nil
        }
        var items: [ListingDocument] = []
        for itemID in offer.itemIDs {
            if let item = try await readableListing(itemID) { items.append(item) }
        }
        let feedListings = try await feed.feedListings([listing] + items)
        guard let feedListing = feedListings.first(where: { $0.id == offer.listingID }),
              let bidder = try await profiles.profile(uid: bidderUID) else {
            throw FirebaseServiceError.missingProfile
        }
        let offeredItems = feedListings.filter { $0.id != offer.listingID }
        return OfferSummary(offer: offer, listing: feedListing, bidder: UserSummary(bidder), items: offeredItems)
    }

    /// Newest first, leaving out anyone blocked either way. Sorted here so the queries need no composite index.
    private func summaries(of query: Query) async throws -> [OfferSummary] {
        let blocked = try await blocks.blockedUIDs()
        var summaries: [OfferSummary] = []
        for document in try await query.getDocuments().documents {
            let parties = ["seller_id", "bidder_id"].compactMap { document.get($0) as? String }
            guard blocked.isDisjoint(with: parties) else { continue }
            if let summary = try await summary(of: document) { summaries.append(summary) }
        }
        return summaries.sorted { $0.offer.createdAt > $1.offer.createdAt }
    }

    /// An offered item that's reserved, passed down, or withdrawn (unreadable) can't be traded.
    private func itemsAreActive(_ itemIDs: [UUID]) async throws -> Bool {
        for itemID in itemIDs {
            guard try await readableListing(itemID)?.listing.status == .active else { return false }
        }
        return true
    }

    /// A status change the rules allow only while the offer is pending; anything already settled stays as it is.
    private func settlePendingOffer(id: UUID, as status: OfferStatus) async throws {
        let document = offerDocument(id)
        guard try await Self.offer(from: document.getDocument()).status == .pending else { return }
        try await document.updateData(["status": status.rawValue])
    }

    /// nil when the rules hide it: someone else's withdrawn listing.
    private func readableListing(_ id: UUID) async throws -> ListingDocument? {
        do {
            return try ListingDocument(try await listingDocument(id).getDocument())
        } catch let error as FirestoreErrorCode where error.code == .permissionDenied {
            return nil
        }
    }

    static func offer(from snapshot: DocumentSnapshot) throws -> Offer {
        guard let bidderUID = snapshot.get("bidder_id") as? String else { throw FirebaseServiceError.malformedDocument }
        return try snapshot.decoded(as: Offer.self, replacing: ["id": snapshot.documentID, "bidder_id": UUID(firebaseUID: bidderUID).uuidString])
    }

    private func signedInUID() throws -> String {
        guard let uid = auth.currentUser?.uid else { throw FirebaseServiceError.notSignedIn }
        return uid
    }

    private var offersCollection: CollectionReference { firestore.collection("offers") }
    private func offerDocument(_ id: UUID) -> DocumentReference { offersCollection.document(id.uuidString) }
    private func listingDocument(_ id: UUID) -> DocumentReference { firestore.document("listings/\(id.uuidString)") }
    private func chatDocument(_ id: UUID) -> DocumentReference { firestore.document("chats/\(id.uuidString)") }
}
