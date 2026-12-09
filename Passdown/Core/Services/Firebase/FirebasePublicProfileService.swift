import FirebaseFirestore
import Foundation

/// A student's profile page: who they are, and their track record on their campus.
// Firestore is documented as thread-safe but not marked Sendable.
struct FirebasePublicProfileService: PublicProfileServiceProtocol, @unchecked Sendable {
    let firestore: Firestore
    let campuses: FirebaseCampusService
    let profiles: FirebaseProfileService

    func publicProfile(userID: UUID) async throws -> PublicProfile {
        guard let uid = await profiles.uid(for: userID), let profile = try await profiles.profile(uid: uid) else {
            throw FirebaseServiceError.missingProfile
        }
        let campusID = profile.campusID.uuidString
        async let campusName = campuses.name(ofCampus: campusID)
        async let passedDownCount = passedDownCount(uid: uid, campusID: campusID)
        async let ratings = ratings(of: uid, campusID: campusID)
        var user = UserSummary(profile)
        let (name, passedDown, rating) = try await (campusName, passedDownCount, ratings)
        user.rating = rating.average
        // Offers are private to their two parties, so no one else can count them, and exchanges
        // can't complete on Firebase yet. Counting them needs a record Passed Down writes (Phase 6).
        return PublicProfile(
            user: user, campusName: name, exchangeCount: 0, passedDownCount: passedDown,
            rating: rating.average, ratingCount: rating.count
        )
    }

    private func passedDownCount(uid: String, campusID: String) async throws -> Int {
        let snapshot = try await firestore.collection("listings")
            .whereField("owner_id", isEqualTo: uid)
            .whereField("campus_id", isEqualTo: campusID)
            .whereField("status", isEqualTo: ListingStatus.passedDown.rawValue)
            .count
            .getAggregation(source: .server)
        return snapshot.count.intValue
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
