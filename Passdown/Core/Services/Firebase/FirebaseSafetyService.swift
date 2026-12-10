import FirebaseAuth
import FirebaseFirestore
import Foundation

/// Reports, blocks, and ratings, each written exactly as the security rules check it.
// Auth and Firestore are documented as thread-safe but not marked Sendable.
struct FirebaseSafetyService: SafetyServiceProtocol, @unchecked Sendable {
    let auth: Auth
    let firestore: Firestore
    let campuses: FirebaseCampusService
    let profiles: FirebaseProfileService
    let publicProfiles: FirebasePublicProfileService
    let offers: FirebaseOfferService
    let blocks: FirebaseBlockList

    /// Exchanges are filed by seller and by bidder, so each side takes its own query.
    func unratedExchanges() async throws -> [OfferSummary] {
        let uid = try signedInUID()
        let campusID = try await campuses.campusID()
        async let asSeller = exchanges(as: "seller_id", uid: uid, campusID: campusID)
        async let asBidder = exchanges(as: "bidder_id", uid: uid, campusID: campusID)
        async let rated = ratedOfferIDs(uid: uid, campusID: campusID)
        async let blockedUIDs = blocks.blockedUIDs()
        let (sold, bought, ratedIDs, blocked) = try await (asSeller, asBidder, rated, blockedUIDs)
        var summaries: [OfferSummary] = []
        // The rules hide an exchange's offer once either person blocks the other.
        for exchange in sold + bought where !ratedIDs.contains(exchange.offerID) && !blocked.contains(exchange.otherUID) {
            if let summary = try await offers.summary(ofOffer: exchange.offerID) { summaries.append(summary) }
        }
        return summaries.sorted { $0.offer.createdAt > $1.offer.createdAt }
    }

    /// Checked here first because the rules refuse a repeat or an early rating without saying which.
    func rate(offerID: UUID, stars: Int, feedback: String) async throws -> PublicProfile {
        let uid = try signedInUID()
        guard Rating.starRange.contains(stars), feedback.count <= Rating.maxFeedbackLength else { throw SafetyError.invalidStars }
        let offer = try await firestore.document("offers/\(offerID.uuidString)").getDocument()
        guard let sellerUID = offer.get("seller_id") as? String, let bidderUID = offer.get("bidder_id") as? String,
              let campusID = offer.get("campus_id") as? String, let listingID = offer.get("listing_id") as? String else {
            throw FirebaseServiceError.malformedDocument
        }
        let listing = try await firestore.document("listings/\(listingID)").getDocument()
        guard offer.get("status") as? String == OfferStatus.accepted.rawValue,
              listing.get("status") as? String == ListingStatus.passedDown.rawValue,
              [sellerUID, bidderUID].contains(uid) else {
            throw SafetyError.ratingNotAllowed
        }
        guard try await !ratedOfferIDs(uid: uid, campusID: campusID).contains(offerID) else { throw SafetyError.alreadyRated }

        let rateeUID = uid == sellerUID ? bidderUID : sellerUID
        try await firestore.document("ratings/\(offerID.uuidString)_\(uid)").setData([
            "offer_id": offerID.uuidString,
            "rater_id": uid,
            "ratee_id": rateeUID,
            "campus_id": campusID,
            "stars": stars,
            "feedback": feedback,
            "created_at": FieldValue.serverTimestamp(),
        ])
        return try await publicProfiles.publicProfile(uid: rateeUID)
    }

    /// The block goes in the same batch, so a report never lands without the block it asked for.
    func report(_ report: ReportDraft) async throws {
        let uid = try signedInUID()
        guard let targetUID = await profiles.uid(for: report.targetUserID) else { throw FirebaseServiceError.missingProfile }
        var fields: [String: Any] = [
            "reporter_id": uid,
            "target_user_id": targetUID,
            "reason": report.reason.rawValue,
            "details": report.details,
            "created_at": FieldValue.serverTimestamp(),
        ]
        if let listingID = report.listingID { fields["listing_id"] = listingID.uuidString }
        if let chatID = report.chatID { fields["chat_id"] = chatID.uuidString }
        let batch = firestore.batch()
        batch.setData(fields, forDocument: firestore.collection("reports").document())
        if report.alsoBlock {
            batch.setData([
                "blocker_id": uid,
                "blocked_id": targetUID,
                "created_at": FieldValue.serverTimestamp(),
            ], forDocument: firestore.document("blocks/\(uid)_\(targetUID)"))
        }
        try await batch.commit()
    }

    private func exchanges(as party: String, uid: String, campusID: String) async throws -> [(offerID: UUID, otherUID: String)] {
        try await firestore.collection("exchanges")
            .whereField("campus_id", isEqualTo: campusID)
            .whereField(party, isEqualTo: uid)
            .getDocuments()
            .documents
            .map { document in
                let parties = ["seller_id", "bidder_id"].compactMap { document.get($0) as? String }
                guard let offerID = UUID(uuidString: document.documentID), let otherUID = parties.first(where: { $0 != uid }) else {
                    throw FirebaseServiceError.malformedDocument
                }
                return (offerID, otherUID)
            }
    }

    /// Queried rather than read by ID: the rules refuse a read of a rating that doesn't exist.
    private func ratedOfferIDs(uid: String, campusID: String) async throws -> Set<UUID> {
        let ratings = try await firestore.collection("ratings")
            .whereField("campus_id", isEqualTo: campusID)
            .whereField("rater_id", isEqualTo: uid)
            .getDocuments()
        return Set(ratings.documents.compactMap { ($0.get("offer_id") as? String).flatMap(UUID.init(uuidString:)) })
    }

    private func signedInUID() throws -> String {
        guard let uid = auth.currentUser?.uid else { throw FirebaseServiceError.notSignedIn }
        return uid
    }
}

/// People I've blocked and people who've blocked me. The rules refuse reading their documents by
/// ID but can't filter a query, so every list leaves them out with this.
// Auth and Firestore are documented as thread-safe but not marked Sendable.
struct FirebaseBlockList: @unchecked Sendable {
    let auth: Auth
    let firestore: Firestore

    /// Fetched fresh each time, since the other person can block me while the app is open.
    func blockedUIDs() async throws -> Set<String> {
        guard let uid = auth.currentUser?.uid else { throw FirebaseServiceError.notSignedIn }
        async let blockedByMe = uids("blocked_id", inBlocksWhere: "blocker_id", is: uid)
        async let blockingMe = uids("blocker_id", inBlocksWhere: "blocked_id", is: uid)
        return try await Set(blockedByMe + blockingMe)
    }

    private func uids(_ field: String, inBlocksWhere filterField: String, is uid: String) async throws -> [String] {
        try await firestore.collection("blocks")
            .whereField(filterField, isEqualTo: uid)
            .getDocuments()
            .documents
            .compactMap { $0.get(field) as? String }
    }
}
