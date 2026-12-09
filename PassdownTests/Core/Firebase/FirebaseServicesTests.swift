import Foundation
import Testing
@testable import Passdown

/// The Firebase services against the local emulators and the real security rules. Run with:
/// firebase emulators:exec --only auth,firestore --project demo-passdown \
///   "npm --prefix firebase run seed -- seed/test-campus.json && TEST_RUNNER_PASSDOWN_FIREBASE_EMULATORS=1 xcodebuild test ..."
@Suite(.serialized, .enabled(if: AuthEmulator.isRunning))
struct FirebaseServicesTests {
    private let backend = FirebaseBackend.emulators(appName: "services-tests")
    private let password = "correct horse"
    private let jpeg = Data((0..<4_096).map { UInt8($0 % 251) })

    private func newCampusEmail() -> String {
        "student-\(UUID().uuidString.prefix(8).lowercased())@\(DummySeed.campusDomain)"
    }

    /// Signs up a new Northlake student and confirms their email; they're signed in with no profile.
    private func signUpConfirmedStudent() async throws -> String {
        let email = newCampusEmail()
        _ = try await backend.auth.signIn(email: email, password: password)
        try await AuthEmulator.tapVerificationLink(sentTo: email)
        _ = try await backend.auth.checkEmailVerification()
        return email
    }

    /// A new student with a finished profile, signed in.
    private func signUpStudent(firstName: String) async throws -> Profile {
        _ = try await signUpConfirmedStudent()
        return try await backend.profile.completeProfile(firstName: firstName, lastInitial: "L", classYear: nil)
    }

    private func makeDraft(title: String, category: ListingCategory = .appliances) -> ListingDraft {
        var draft = ListingDraft()
        draft.title = title
        draft.description = "Cold."
        draft.category = category
        draft.condition = .good
        draft.options = [.free]
        draft.availableUntil = .now.addingTimeInterval(3 * 86_400)
        draft.pickupAreaID = PreviewData.northCampus.id
        return draft
    }

    @Test func nonCampusEmailIsRejectedBeforeAnAccountExists() async throws {
        try await backend.auth.signOut()

        await #expect(throws: AuthError.domainNotAllowed) {
            try await backend.auth.signIn(email: "ava@gmail.com", password: password)
        }
        #expect(await backend.auth.currentSession() == nil)
    }

    @Test func newStudentConfirmsTheirEmailThenSetsUpAProfile() async throws {
        try await backend.auth.signOut()
        let email = newCampusEmail()

        #expect(try await backend.auth.signIn(email: email, password: password) == .needsEmailVerification)
        #expect(await backend.auth.currentSession() == nil, "An unconfirmed account counts as signed out")
        #expect(try await backend.auth.checkEmailVerification() == .needsEmailVerification)

        try await AuthEmulator.tapVerificationLink(sentTo: email)

        #expect(try await backend.auth.checkEmailVerification() == .signedIn(nil))
        let session = try #require(await backend.auth.currentSession())
        let profile = try await backend.profile.completeProfile(firstName: "Ava", lastInitial: "L", classYear: 2028)
        #expect(profile.id == session.userID)
        #expect(profile.campusID == DummySeed.campus.id)
        #expect(profile.role == .student)
        #expect(profile.verification == .student)
        #expect(try await backend.profile.currentProfile() == profile)

        try await backend.auth.signOut()
        #expect(try await backend.auth.signIn(email: email, password: password) == .signedIn(profile))
    }

    @Test func wrongPasswordIsRejected() async throws {
        let email = try await signUpConfirmedStudent()
        try await backend.auth.signOut()

        await #expect(throws: AuthError.wrongPassword) {
            try await backend.auth.signIn(email: email, password: "not my password")
        }
    }

    @Test func campusComesWithItsPickupSpots() async throws {
        _ = try await signUpConfirmedStudent()
        _ = try await backend.profile.completeProfile(firstName: "Ava", lastInitial: "L", classYear: nil)

        let campus = try await backend.campus.currentCampus()

        #expect(campus.id == DummySeed.campus.id)
        #expect(campus.name == DummySeed.campus.name)
        #expect(campus.timeZoneIdentifier == "America/New_York")
        #expect(Set(campus.areas) == Set(DummySeed.campus.areas))
    }

    @Test func listingWithPhotosIsCreatedListedAndEdited() async throws {
        let owner = try await signUpStudent(firstName: "Ava")
        var draft = makeDraft(title: "Mini fridge")
        draft.options = [.sell, .bid]
        draft.priceDollars = 30
        draft.bidDeadline = .now.addingTimeInterval(2 * 86_400)
        let photoPath = try await backend.listing.uploadPhoto(jpeg, listingID: draft.listingID)
        let secondPhotoPath = try await backend.listing.uploadPhoto(Data(jpeg.reversed()), listingID: draft.listingID)
        draft.photos = [DraftPhoto(uploadedPath: photoPath), DraftPhoto(uploadedPath: secondPhotoPath)]

        let created = try await backend.listing.createListing(draft)

        #expect(created.id == draft.listingID)
        #expect(created.ownerID == owner.id)
        #expect(created.campusID == DummySeed.campus.id)
        #expect(created.status == .active)
        #expect(created.visibility == .campusOnly)
        #expect(created.sortedOptions == [.sell, .bid])
        #expect(created.priceDollars == 30)
        #expect(created.photos == [ListingPhoto(storagePath: photoPath, position: 0), ListingPhoto(storagePath: secondPhotoPath, position: 1)])
        #expect(try await backend.listing.myListings().map(\.id) == [draft.listingID])

        draft.title = "Mini fridge (3.1 cu ft)"
        draft.options = [.free]
        draft.priceDollars = nil
        draft.bidDeadline = nil
        let edited = try await backend.listing.updateListing(draft)

        #expect(edited.title == "Mini fridge (3.1 cu ft)")
        #expect(edited.options == [.free])
        #expect(edited.priceDollars == nil)
        #expect(edited.bidDeadline == nil)
        #expect(edited.createdAt == created.createdAt)

        let photoFile = try #require(try await backend.listing.photoURLs(for: [photoPath])[photoPath])
        #expect(photoFile.isFileURL)
        #expect(try Data(contentsOf: photoFile) == jpeg)
    }

    @Test func classmatesListingShowsInTheirFeed() async throws {
        let seller = try await signUpStudent(firstName: "Ava")
        var draft = makeDraft(title: "Desk lamp", category: .decor)
        draft.photos = [DraftPhoto(uploadedPath: try await backend.listing.uploadPhoto(jpeg, listingID: draft.listingID))]
        _ = try await backend.listing.createListing(draft)
        _ = try await signUpStudent(firstName: "Ben")
        let feed = AppServices.live(firebase: backend).feed

        let page = try await feed.feed(FeedRequest(limit: 50))

        let item = try #require(page.items.first { $0.id == draft.listingID })
        #expect(item.seller.id == seller.id)
        #expect(item.seller.displayName == "Ava L.")
        #expect(try Data(contentsOf: #require(item.coverPhotoURL)) == jpeg)
        #expect(try await feed.listing(id: draft.listingID) == item)
    }

    @Test func feedPagesNewestFirstAndFiltersOnDevice() async throws {
        _ = try await signUpStudent(firstName: "Ava")
        let tag = "tag\(UUID().uuidString.prefix(8))"
        var postedIDs: [UUID] = []
        for (title, category) in [("Lamp", ListingCategory.decor), ("Futon", .furniture), ("Kettle", .appliances)] {
            let draft = makeDraft(title: "\(title) \(tag)", category: category)
            _ = try await backend.listing.createListing(draft)
            postedIDs.append(draft.listingID)
        }
        _ = try await signUpStudent(firstName: "Ben")
        let feed = AppServices.live(firebase: backend).feed

        let firstPage = try await feed.feed(FeedRequest(query: tag, limit: 2))
        let firstPageEnd = try #require(firstPage.nextCursor)
        let secondPage = try await feed.feed(FeedRequest(query: tag, cursor: firstPageEnd, limit: 2))
        let furniture = try await feed.feed(FeedRequest(filters: FeedFilters(category: .furniture), query: tag))

        #expect(firstPage.items.map(\.id) == [postedIDs[2], postedIDs[1]])
        #expect(secondPage.items.map(\.id) == [postedIDs[0]])
        #expect(secondPage.nextCursor == nil)
        #expect(furniture.items.map(\.id) == [postedIDs[1]])
    }

    /// Passing down and rating aren't on Firebase yet, so the admin API stands in for them; Ben's reads
    /// still go through the rules.
    @Test func classmatesProfileShowsTheirStats() async throws {
        _ = try await signUpStudent(firstName: "Ava")
        let draft = makeDraft(title: "Desk lamp", category: .decor)
        _ = try await backend.listing.createListing(draft)
        let listingPath = "listings/\(draft.listingID.uuidString)"
        let avaUID = try await FirestoreEmulatorAdmin.string("owner_id", in: listingPath)
        let campusID = try await FirestoreEmulatorAdmin.string("campus_id", in: listingPath)
        try await FirestoreEmulatorAdmin.set(["status": ["stringValue": "passed_down"]], in: listingPath)
        for stars in [4, 5] {
            try await FirestoreEmulatorAdmin.set([
                "rater_id": ["stringValue": "rater-\(stars)"],
                "ratee_id": ["stringValue": avaUID],
                "campus_id": ["stringValue": campusID],
                "stars": ["integerValue": "\(stars)"],
            ], in: "ratings/\(UUID().uuidString)")
        }
        _ = try await signUpStudent(firstName: "Ben")
        let services = AppServices.live(firebase: backend)

        let seller = try await services.feed.listing(id: draft.listingID).seller
        let profile = try await services.publicProfiles.publicProfile(userID: seller.id)

        #expect(profile.user.displayName == "Ava L.")
        #expect(profile.campusName == "Northlake University")
        #expect(profile.passedDownCount == 1)
        #expect(profile.exchangeCount == 0)
        #expect(profile.rating == 4.5)
        #expect(profile.ratingCount == 2)
        #expect(profile.user.rating == 4.5)
    }

    @Test func ownProfileStartsWithNoStats() async throws {
        let me = try await signUpStudent(firstName: "Cam")

        let profile = try await AppServices.live(firebase: backend).publicProfiles.publicProfile(userID: me.id)

        #expect(profile.user.displayName == "Cam L.")
        #expect(profile.campusName == "Northlake University")
        #expect(profile.passedDownCount == 0)
        #expect(profile.exchangeCount == 0)
        #expect(profile.rating == nil)
        #expect(profile.ratingCount == 0)
    }

    /// App IDs are hashes of Firebase uids, so only people the app has already loaded can be looked up.
    @Test func unseenPersonIsMissing() async throws {
        _ = try await signUpStudent(firstName: "Dee")

        await #expect(throws: FirebaseServiceError.missingProfile) {
            try await AppServices.live(firebase: backend).publicProfiles.publicProfile(userID: UUID())
        }
    }
}

/// The Firestore emulator's REST API with its admin token, which skips the security rules.
private enum FirestoreEmulatorAdmin {
    private static let documents = "http://127.0.0.1:8080/v1/projects/\(FirebaseBackend.emulatorProjectID)/databases/(default)/documents"

    static func string(_ field: String, in path: String) async throws -> String {
        let (data, _) = try await URLSession.shared.data(for: request(path))
        let document = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let fields = try #require(document["fields"] as? [String: [String: Any]])
        return try #require(fields[field]?["stringValue"] as? String)
    }

    /// Sets these fields in REST form ({"stringValue": …}), keeping the document's others; creates it if missing.
    static func set(_ fields: [String: [String: String]], in path: String) async throws {
        var request = try request(path, query: fields.keys.map { "updateMask.fieldPaths=\($0)" }.joined(separator: "&"))
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["fields": fields])
        let (_, response) = try await URLSession.shared.data(for: request)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
    }

    private static func request(_ path: String, query: String? = nil) throws -> URLRequest {
        var request = URLRequest(url: try #require(URL(string: "\(documents)/\(path)" + (query.map { "?\($0)" } ?? ""))))
        request.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        return request
    }
}
