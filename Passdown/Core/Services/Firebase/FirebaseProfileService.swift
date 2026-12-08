import FirebaseAuth
import FirebaseFirestore
import Foundation

// Auth and Firestore are documented as thread-safe but not marked Sendable.
struct FirebaseProfileService: ProfileServiceProtocol, @unchecked Sendable {
    let auth: Auth
    let firestore: Firestore
    let campuses: FirebaseCampusService

    func currentProfile() async throws -> Profile? {
        guard let uid = auth.currentUser?.uid else { return nil }
        return try await profile(uid: uid)
    }

    func profile(uid: String) async throws -> Profile? {
        let snapshot = try await firestore.document("profiles/\(uid)").getDocument()
        guard snapshot.exists else { return nil }
        return try snapshot.decoded(as: Profile.self, replacing: ["id": UUID(firebaseUID: uid).uuidString])
    }

    /// The rules set the campus from the verified email and only allow student role and verification.
    func completeProfile(firstName: String, lastInitial: String, classYear: Int?) async throws -> Profile {
        guard let user = auth.currentUser, let email = user.email else { throw FirebaseServiceError.notSignedIn }
        guard let campusID = try await campuses.campusID(forEmail: email) else { throw AuthError.domainNotAllowed }
        try await firestore.document("profiles/\(user.uid)").setData([
            "campus_id": campusID.uuidString,
            "role": Profile.Role.student.rawValue,
            "verification": Profile.Verification.student.rawValue,
            "first_name": firstName,
            "last_initial": lastInitial,
            "class_year": classYear.map { $0 as Any } ?? NSNull(),
            "created_at": FieldValue.serverTimestamp(),
        ])
        return Profile(
            id: UUID(firebaseUID: user.uid),
            campusID: campusID,
            role: .student,
            firstName: firstName,
            lastInitial: lastInitial,
            classYear: classYear,
            verification: .student
        )
    }
}
