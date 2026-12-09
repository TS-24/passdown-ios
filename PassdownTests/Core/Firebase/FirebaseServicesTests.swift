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

    @Test func listingWithAPhotoIsCreatedListedAndEdited() async throws {
        _ = try await signUpConfirmedStudent()
        let owner = try await backend.profile.completeProfile(firstName: "Ava", lastInitial: "L", classYear: nil)
        let jpeg = Data((0..<4_096).map { UInt8($0 % 251) })
        var draft = ListingDraft()
        draft.title = "Mini fridge"
        draft.description = "Cold."
        draft.category = .appliances
        draft.condition = .good
        draft.options = [.sell, .bid]
        draft.priceDollars = 30
        draft.availableUntil = .now.addingTimeInterval(3 * 86_400)
        draft.bidDeadline = .now.addingTimeInterval(2 * 86_400)
        draft.pickupAreaID = PreviewData.northCampus.id
        let photoPath = try await backend.listing.uploadPhoto(jpeg, listingID: draft.listingID)
        draft.uploadedPhotoPath = photoPath

        let created = try await backend.listing.createListing(draft)

        #expect(created.id == draft.listingID)
        #expect(created.ownerID == owner.id)
        #expect(created.campusID == DummySeed.campus.id)
        #expect(created.status == .active)
        #expect(created.visibility == .campusOnly)
        #expect(created.sortedOptions == [.sell, .bid])
        #expect(created.priceDollars == 30)
        #expect(created.coverPhotoPath == photoPath)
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
}
