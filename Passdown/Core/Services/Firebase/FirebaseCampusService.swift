import FirebaseAuth
import FirebaseFirestore
import Foundation

// Auth and Firestore are documented as thread-safe but not marked Sendable.
struct FirebaseCampusService: CampusServiceProtocol, @unchecked Sendable {
    let auth: Auth
    let firestore: Firestore

    /// The campus an email belongs to, matching the security rules: the address's domain, or the
    /// domain one level up (mail.northlake.edu counts as northlake.edu). Campuses are public, so
    /// this works before sign-in. It asks the server, because an empty offline cache would read as
    /// "not a campus email".
    func campusID(forEmail email: String) async throws -> UUID? {
        guard let domain = email.lowercased().split(separator: "@").last.map(String.init) else { return nil }
        let parentDomain = domain.split(separator: ".", maxSplits: 1).dropFirst().first.map(String.init)
        let snapshot = try await firestore.collection("campuses")
            .whereField("email_domains", arrayContainsAny: [domain] + (parentDomain.map { [$0] } ?? []))
            .limit(to: 1)
            .getDocuments(source: .server)
        return snapshot.documents.first.flatMap { UUID(uuidString: $0.documentID) }
    }

    /// Which listings the signed-in person may query, from their profile.
    func listingScope() async throws -> ListingScope {
        guard let uid = auth.currentUser?.uid else { throw FirebaseServiceError.notSignedIn }
        let profile = try await firestore.document("profiles/\(uid)").getDocument()
        guard let campusID = profile.get("campus_id") as? String else { throw FirebaseServiceError.missingProfile }
        return ListingScope(campusID: campusID, sharedOnly: profile.get("role") as? String == Profile.Role.community.rawValue)
    }

    /// The signed-in student's campus, from their profile.
    func campusID() async throws -> String {
        guard let uid = auth.currentUser?.uid else { throw FirebaseServiceError.notSignedIn }
        let profile = try await firestore.document("profiles/\(uid)").getDocument()
        guard let campusID = profile.get("campus_id") as? String else { throw FirebaseServiceError.missingProfile }
        return campusID
    }

    func name(ofCampus campusID: String) async throws -> String {
        guard let name = try await firestore.document("campuses/\(campusID)").getDocument().get("name") as? String else {
            throw FirebaseServiceError.malformedDocument
        }
        return name
    }

    func currentCampus() async throws -> Campus {
        let campusID = try await self.campusID()
        let campus = try await firestore.document("campuses/\(campusID)").getDocument()
        let areas = try await firestore.collection("campuses/\(campusID)/areas").order(by: "name").getDocuments()
        let areaFields = areas.documents.map { $0.data().merging(["id": $0.documentID]) { _, id in id } }
        return try campus.decoded(as: Campus.self, replacing: ["id": campus.documentID, "campus_areas": areaFields])
    }
}

/// A campus's listings, narrowed for community members to the ones shared with them.
struct ListingScope: Sendable {
    let campusID: String
    let sharedOnly: Bool

    /// The rules only answer a community member's query that filters on visibility.
    func apply(to query: Query) -> Query {
        let campusListings = query.whereField("campus_id", isEqualTo: campusID)
        guard sharedOnly else { return campusListings }
        return campusListings.whereField("visibility", isEqualTo: ListingVisibility.campusPlusCommunity.rawValue)
    }
}
