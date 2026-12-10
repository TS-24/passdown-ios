import FirebaseFirestore
import Foundation

/// A student's profile page: who they are, and their track record on their campus.
// Firestore is documented as thread-safe but not marked Sendable.
struct FirebasePublicProfileService: PublicProfileServiceProtocol, @unchecked Sendable {
    let firestore: Firestore
    let campuses: FirebaseCampusService
    let profiles: FirebaseProfileService

    func publicProfile(userID: UUID) async throws -> PublicProfile {
        guard let uid = await profiles.uid(for: userID) else { throw FirebaseServiceError.missingProfile }
        return try await publicProfile(uid: uid)
    }

    func publicProfile(uid: String) async throws -> PublicProfile {
        // A deleted account's profile disappears for everyone.
        guard let profile = try await profiles.profile(uid: uid), profile.deletedAt == nil else { throw FirebaseServiceError.missingProfile }
        let campusID = profile.campusID.uuidString
        async let campusName = campuses.name(ofCampus: campusID)
        async let passedDownCount = passedDownCount(uid: uid, campusID: campusID)
        async let ratings = ratings(of: uid, campusID: campusID)
        async let exchangeCount = exchangeCount(uid: uid, campusID: campusID)
        var user = UserSummary(profile)
        let (name, passedDown, rating, exchanges) = try await (campusName, passedDownCount, ratings, exchangeCount)
        user.rating = rating.average
        return PublicProfile(
            user: user, campusName: name, exchangeCount: exchanges, passedDownCount: passedDown,
            rating: rating.average, ratingCount: rating.count
        )
    }

    /// Exchanges as either party, from the records Passed Down writes: offers are private to their two parties.
    func exchangeCount(uid: String, campusID: String) async throws -> Int {
        async let asSeller = exchangeCount(uid: uid, as: "seller_id", campusID: campusID)
        async let asBidder = exchangeCount(uid: uid, as: "bidder_id", campusID: campusID)
        return try await asSeller + asBidder
    }

    private func exchangeCount(uid: String, as party: String, campusID: String) async throws -> Int {
        try await firestore.collection("exchanges")
            .whereField("campus_id", isEqualTo: campusID)
            .whereField(party, isEqualTo: uid)
            .count
            .getAggregation(source: .server)
            .count.intValue
    }

    /// Community members count only the listings shared with them, the ones the rules let them query.
    private func passedDownCount(uid: String, campusID: String) async throws -> Int {
        var query = firestore.collection("listings")
            .whereField("owner_id", isEqualTo: uid)
            .whereField("campus_id", isEqualTo: campusID)
            .whereField("status", isEqualTo: ListingStatus.passedDown.rawValue)
        if try await campuses.listingScope().sharedOnly {
            query = query.whereField("visibility", isEqualTo: ListingVisibility.campusPlusCommunity.rawValue)
        }
        return try await query.count.getAggregation(source: .server).count.intValue
    }

    private func ratings(of uid: String, campusID: String) async throws -> (average: Double?, count: Int) {
        let snapshot = try await firestore.collection("ratings")
            .whereField("campus_id", isEqualTo: campusID)
            .whereField("ratee_id", isEqualTo: uid)
            .aggregate([.count(), .average("stars")])
            .getAggregation(source: .server)
        // An empty average comes back as NSNull.
        return ((snapshot.get(.average("stars")) as? NSNumber)?.doubleValue, snapshot.count.intValue)
    }
}
