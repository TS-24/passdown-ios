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
        try await signUpStudentWithEmail(firstName: firstName).profile
    }

    /// The same, with the email to sign back in as them once someone else has signed up.
    private func signUpStudentWithEmail(firstName: String) async throws -> (profile: Profile, email: String) {
        let email = try await signUpConfirmedStudent()
        return (try await backend.profile.completeProfile(firstName: firstName, lastInitial: "L", classYear: nil), email)
    }

    private func signIn(_ email: String) async throws {
        _ = try await backend.auth.signIn(email: email, password: password)
    }

    private func post(_ title: String, options: Set<ExchangeOption> = [.free]) async throws -> UUID {
        var draft = makeDraft(title: title, category: .furniture)
        draft.options = options
        _ = try await backend.listing.createListing(draft)
        return draft.listingID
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

    /// Ben trades his ottoman for Ava's desk, they chat, and Ava marks it Passed Down.
    @Test func offerLifecycleRunsEndToEnd() async throws {
        let ava = try await signUpStudentWithEmail(firstName: "Ava")
        let desk = try await post("Desk", options: [.trade])
        let ben = try await signUpStudentWithEmail(firstName: "Ben")
        let ottoman = try await post("Ottoman")
        let services = AppServices.live(firebase: backend)

        let sent = try await services.offers.submitOffer(OfferDraft(listingID: desk, kind: .offer, itemIDs: [ottoman], note: "Swap?"))
        #expect(sent.offer.status == .pending)
        #expect(sent.items.map(\.id) == [ottoman])

        try await signIn(ava.email)
        let received = try await services.offers.receivedOffers()
        #expect(received.map(\.id) == [sent.id])
        #expect(received.first?.bidder.displayName == "Ben L.")
        let accepted = try await services.offers.acceptOffer(id: sent.id)
        #expect(accepted.offer.status == .accepted)
        #expect(accepted.listing.listing.status == .reserved)
        #expect(accepted.items.map(\.listing.status) == [.reserved])
        let chat = try await services.chats.chat(forOffer: sent.id)
        #expect(chat.otherPerson.id == ben.profile.id)

        try await signIn(ben.email)
        _ = try await services.chats.send("Friday at the union?", chatID: chat.id)
        try await signIn(ava.email)
        var messages = services.chats.messages(chatID: chat.id).makeAsyncIterator()
        let message = try await messages.next()
        #expect(message?.body == "Friday at the union?")
        #expect(message?.senderID == ben.profile.id)

        let result = try await services.offers.markPassedDown(listingID: desk)
        #expect(Set(result.closedTitles) == ["Desk", "Ottoman"])
        #expect(result.exchangeCount == 1)
        #expect(try await services.publicProfiles.publicProfile(userID: ava.profile.id).exchangeCount == 1)
        #expect(try await services.publicProfiles.publicProfile(userID: ben.profile.id).exchangeCount == 1)
    }

    /// The rules can't query, so one pending offer per bidder per listing is the app's to keep.
    @Test func secondPendingOfferIsRefused() async throws {
        _ = try await signUpStudent(firstName: "Ava")
        let lamp = try await post("Lamp")
        _ = try await signUpStudent(firstName: "Ben")
        let offers = AppServices.live(firebase: backend).offers

        _ = try await offers.submitOffer(OfferDraft(listingID: lamp, kind: .claim))

        await #expect(throws: OfferError.alreadyPending) {
            try await offers.submitOffer(OfferDraft(listingID: lamp, kind: .claim))
        }
    }

    @Test func acceptingClosesTheOtherOffers() async throws {
        let ava = try await signUpStudentWithEmail(firstName: "Ava")
        let lamp = try await post("Lamp")
        let offers = AppServices.live(firebase: backend).offers
        _ = try await signUpStudent(firstName: "Ben")
        let bens = try await offers.submitOffer(OfferDraft(listingID: lamp, kind: .claim))
        _ = try await signUpStudent(firstName: "Cam")
        let cams = try await offers.submitOffer(OfferDraft(listingID: lamp, kind: .claim))
        try await signIn(ava.email)

        _ = try await offers.acceptOffer(id: bens.id)

        let statuses = try await offers.offers(forListing: lamp).map { [$0.id: $0.offer.status] }
        #expect(statuses == [[cams.id: .closed], [bens.id: .accepted]])
    }

    @Test func declineAndWithdrawSettleOffers() async throws {
        let ava = try await signUpStudentWithEmail(firstName: "Ava")
        let lamp = try await post("Lamp")
        let offers = AppServices.live(firebase: backend).offers
        _ = try await signUpStudent(firstName: "Ben")
        let bens = try await offers.submitOffer(OfferDraft(listingID: lamp, kind: .claim))
        _ = try await signUpStudent(firstName: "Cam")
        let cams = try await offers.submitOffer(OfferDraft(listingID: lamp, kind: .claim))

        try await offers.withdrawOffer(id: cams.id)
        try await signIn(ava.email)
        try await offers.declineOffer(id: bens.id)

        let statuses = try await offers.receivedOffers().map { [$0.id: $0.offer.status] }
        #expect(statuses == [[cams.id: .withdrawn], [bens.id: .declined]])
    }

    /// Withdrawing a listing closes the offers on it and withdraws its owner's offers that used it as an item.
    @Test func withdrawingAListingClosesItsOffers() async throws {
        let ava = try await signUpStudentWithEmail(firstName: "Ava")
        let desk = try await post("Desk", options: [.trade])
        let lamp = try await post("Lamp")
        _ = try await signUpStudent(firstName: "Ben")
        let rug = try await post("Rug")
        let offers = AppServices.live(firebase: backend).offers
        let claim = try await offers.submitOffer(OfferDraft(listingID: lamp, kind: .claim))
        let trade = try await offers.submitOffer(OfferDraft(listingID: desk, kind: .offer, itemIDs: [rug]))

        try await offers.withdrawListing(id: rug)
        try await signIn(ava.email)
        try await offers.withdrawListing(id: lamp)

        #expect(try await offers.offers(forListing: lamp).map(\.offer.status) == [.closed])
        #expect(try await offers.offers(forListing: desk).map(\.offer.status) == [.withdrawn])
        #expect(try await offers.offers(forListing: desk).first?.id == trade.id)
        #expect(try await offers.offers(forListing: lamp).first?.id == claim.id)
    }

    /// Ben reports Ava's listing without blocking her: moderators get the report, and Ava stays in his feed.
    @Test func reportWithoutBlockingFilesOnlyTheReport() async throws {
        _ = try await signUpStudent(firstName: "Ava")
        let lamp = try await post("Lamp")
        _ = try await signUpStudent(firstName: "Ben")
        let services = AppServices.live(firebase: backend)
        let ava = try await services.feed.listing(id: lamp).seller

        try await services.safety.report(ReportDraft(targetUserID: ava.id, listingID: lamp, reason: .misleadingListing, details: "Not a lamp", alsoBlock: false))

        let reports = try await FirestoreEmulatorAdmin.stringFields(ofDocumentsIn: "reports")
        let report = try #require(reports.first { $0["listing_id"] == lamp.uuidString })
        #expect(report["reason"] == "misleading_listing")
        #expect(report["details"] == "Not a lamp")
        #expect(try await services.feed.feed(FeedRequest(limit: 50)).items.contains { $0.id == lamp })
    }

    /// Ben claimed Ava's lamp and they chat. Once he reports and blocks her, neither sees the other anywhere.
    @Test func reportAndBlockHidesBothPeopleFromEachOther() async throws {
        let ava = try await signUpStudentWithEmail(firstName: "Ava")
        let lamp = try await post("Lamp")
        let rug = try await post("Rug")
        let ben = try await signUpStudentWithEmail(firstName: "Ben")
        let mug = try await post("Mug")
        let services = AppServices.live(firebase: backend)
        let claim = try await services.offers.submitOffer(OfferDraft(listingID: lamp, kind: .claim))
        try await signIn(ava.email)
        _ = try await services.offers.acceptOffer(id: claim.id)
        try await signIn(ben.email)
        let avaSummary = try await services.feed.listing(id: rug).seller

        try await services.safety.report(ReportDraft(targetUserID: avaSummary.id, listingID: rug, reason: .harassment, alsoBlock: true))

        #expect(try await services.feed.feed(FeedRequest(limit: 50)).items.allSatisfy { $0.seller.id != avaSummary.id })
        #expect(try await services.offers.sentOffers().isEmpty)
        #expect(try await services.chats.chats().isEmpty)
        try await signIn(ava.email)
        #expect(try await !services.feed.feed(FeedRequest(limit: 50)).items.contains { $0.id == mug })
        #expect(try await services.offers.receivedOffers().isEmpty)
        #expect(try await services.chats.chats().isEmpty)
    }

    @Test func ratingWaitsForPassedDown() async throws {
        let ava = try await signUpStudentWithEmail(firstName: "Ava")
        let lamp = try await post("Lamp")
        _ = try await signUpStudent(firstName: "Ben")
        let services = AppServices.live(firebase: backend)
        let claim = try await services.offers.submitOffer(OfferDraft(listingID: lamp, kind: .claim))
        try await signIn(ava.email)
        _ = try await services.offers.acceptOffer(id: claim.id)

        await #expect(throws: SafetyError.ratingNotAllowed) {
            try await services.safety.rate(offerID: claim.id, stars: 5, feedback: "")
        }
        #expect(try await services.safety.unratedExchanges().isEmpty)
    }

    /// Ava passes her lamp down to Ben, then each of them rates the other once.
    @Test func eachPartyRatesAPassedDownExchangeOnce() async throws {
        let ava = try await signUpStudentWithEmail(firstName: "Ava")
        let lamp = try await post("Lamp")
        let ben = try await signUpStudentWithEmail(firstName: "Ben")
        let services = AppServices.live(firebase: backend)
        let claim = try await services.offers.submitOffer(OfferDraft(listingID: lamp, kind: .claim))
        try await signIn(ava.email)
        _ = try await services.offers.acceptOffer(id: claim.id)
        _ = try await services.offers.markPassedDown(listingID: lamp)
        #expect(try await services.safety.unratedExchanges().map(\.id) == [claim.id])

        let rated = try await services.safety.rate(offerID: claim.id, stars: 5, feedback: "On time and friendly.")

        #expect(rated.user.id == ben.profile.id)
        #expect(rated.rating == 5)
        #expect(rated.ratingCount == 1)
        #expect(try await services.safety.unratedExchanges().isEmpty)
        await #expect(throws: SafetyError.alreadyRated) {
            try await services.safety.rate(offerID: claim.id, stars: 4, feedback: "")
        }
        try await signIn(ben.email)
        #expect(try await services.safety.unratedExchanges().map(\.id) == [claim.id])
        #expect(try await services.safety.rate(offerID: claim.id, stars: 4, feedback: "").user.id == ava.profile.id)
    }

    /// Ben's mini fridge: Ava asked for one, Cam's kettle is the same kind of thing, and the rest don't fit
    /// or aren't his to see.
    @Test func tradeMatchesRankWhoAskedForItFirst() async throws {
        _ = try await signUpStudent(firstName: "Eve")
        let eves = try await postForTrade("Hot plate", .appliances)
        let ben = try await signUpStudentWithEmail(firstName: "Ben")
        let fridge = try await postForTrade("Mini fridge", .appliances)
        let bensOther = try await postForTrade("Rice cooker", .appliances)
        _ = try await signUpStudent(firstName: "Ava")
        let ottoman = try await postForTrade("Storage ottoman", .furniture, interests: "a mini fridge")
        _ = try await signUpStudent(firstName: "Cam")
        let kettle = try await postForTrade("Kettle", .appliances)
        var toaster = makeDraft(title: "Toaster", category: .appliances)
        toaster.options = [.free]
        _ = try await backend.listing.createListing(toaster)
        try await signIn(ben.email)
        let services = AppServices.live(firebase: backend)
        let eve = try await services.feed.listing(id: eves).seller
        try await services.safety.report(ReportDraft(targetUserID: eve.id, reason: .somethingElse, alsoBlock: true))

        let matches = try await services.search.tradeMatches(for: fridge)

        let mine: Set = [eves, bensOther, ottoman, kettle, toaster.listingID]
        #expect(matches.map(\.id).filter(mine.contains) == [ottoman, kettle])
        #expect(matches.first { $0.id == ottoman }?.reason == "Seller accepts a mini fridge")
    }

    private func postForTrade(_ title: String, _ category: ListingCategory, interests: String? = nil) async throws -> UUID {
        var draft = makeDraft(title: title, category: category)
        draft.options = [.trade]
        draft.tradeInterests = interests
        _ = try await backend.listing.createListing(draft)
        return draft.listingID
    }

    /// Ava invites Dana, who waits for a moderator, then sees only what students share with the community.
    @Test func invitedMemberWaitsForApprovalThenSeesOnlySharedListings() async throws {
        let services = AppServices.live(firebase: backend)
        let ava = try await signUpStudentWithEmail(firstName: "Ava")
        var shared = makeDraft(title: "Shared \(UUID().uuidString.prefix(6))", category: .furniture)
        shared.options = [.free]
        shared.visibility = .campusPlusCommunity
        _ = try await backend.listing.createListing(shared)
        let campusOnlyTitle = "Campus only \(UUID().uuidString.prefix(6))"
        _ = try await post(campusOnlyTitle)
        let invite = try await services.community.createInvite()
        try await backend.auth.signOut()

        #expect(try await services.community.invitePreview(code: invite.code).inviterName == "Ava L.")
        let email = "dana.\(UUID().uuidString.prefix(8).lowercased())@example.com"
        #expect(try await services.community.signUp(inviteCode: invite.code, email: email, password: password) == .needsEmailVerification)
        try await AuthEmulator.tapVerificationLink(sentTo: email)
        #expect(try await backend.auth.checkEmailVerification() == .signedIn(nil))
        let dana = try await services.community.completeCommunityProfile(inviteCode: invite.code, firstName: "Dana", lastInitial: "K")
        #expect(dana.verification == .pending)
        await #expect(throws: (any Error).self) {
            try await services.feed.feed(FeedRequest(limit: 50))
        }

        // A moderator approves Dana in the console.
        let danaUID = try #require(await backend.profile.uid(for: dana.id))
        try await FirestoreEmulatorAdmin.set(["verification": ["stringValue": "community"]], in: "profiles/\(danaUID)")
        #expect(try await services.community.refreshApprovalStatus().verification == .community)
        let titles = try await services.feed.feed(FeedRequest(limit: 100)).items.map(\.listing.title)
        #expect(titles.contains(shared.title))
        #expect(!titles.contains(campusOnlyTitle))
        await #expect(throws: CommunityError.inviteUsed) {
            try await services.community.invitePreview(code: invite.code)
        }

        // Dana claims the shared listing; Ava stops sharing it, which closes the claim.
        let claim = try await services.offers.submitOffer(OfferDraft(listingID: shared.listingID, kind: .claim))
        try await signIn(ava.email)
        #expect(try await services.community.setVisibility(.campusOnly, listingID: shared.listingID).visibility == .campusOnly)
        let offers = try await FirestoreEmulatorAdmin.stringFields(ofDocumentsIn: "offers")
        #expect(offers.first { $0["id"] == claim.id.uuidString }?["status"] == "closed")

        // Back on the sign-in screen, Dana's email signs in without creating anything new.
        guard case .signedIn(let signedIn?) = try await backend.auth.signIn(email: email, password: password) else {
            Issue.record("Dana should sign back in")
            return
        }
        #expect(signedIn.role == .community)
    }

    @Test func studentsGetTwoInvitesAMonth() async throws {
        let services = AppServices.live(firebase: backend)
        _ = try await signUpStudent(firstName: "Ava")
        let first = try await services.community.createInvite()
        _ = try await services.community.createInvite()

        await #expect(throws: CommunityError.noInvitesLeft) {
            try await services.community.createInvite()
        }
        try await services.community.revokeInvite(code: first.code)
        let list = try await services.community.myInvites()
        #expect(list.invites.count == 1)
        #expect(list.remainingThisMonth == 0)
    }

    /// Ava deletes her account. What's still open closes, her name goes, and her email can start over.
    /// The exchange Ben already agreed to stays reserved, but she drops out of his chats.
    @Test func deletingAnAccountClosesWhatsOpenAndClearsTheName() async throws {
        let services = AppServices.live(firebase: backend)
        let ben = try await signUpStudentWithEmail(firstName: "Ben")
        let lampID = try await post("Lamp \(UUID().uuidString.prefix(6))")
        let rugID = try await post("Rug \(UUID().uuidString.prefix(6))")
        try await backend.auth.signOut()

        let ava = try await signUpStudentWithEmail(firstName: "Ava")
        let deskID = try await post("Desk \(UUID().uuidString.prefix(6))")
        let lampClaim = try await services.offers.submitOffer(OfferDraft(listingID: lampID, kind: .claim))
        let rugClaim = try await services.offers.submitOffer(OfferDraft(listingID: rugID, kind: .claim))
        _ = try await services.savedSearches.saveSearch(FeedRequest(query: "lamp"))
        _ = try await services.community.createInvite()
        let avaUID = try #require(await backend.profile.uid(for: ava.profile.id))

        try await signIn(ben.email)
        _ = try await services.offers.acceptOffer(id: lampClaim.id)
        let deskClaim = try await services.offers.submitOffer(OfferDraft(listingID: deskID, kind: .claim))
        #expect(try await services.chats.chats().contains { $0.otherPerson.id == ava.profile.id })
        try await signIn(ava.email)

        await #expect(throws: AuthError.wrongPassword) {
            try await services.savedSearches.deleteAccount(password: "not my password")
        }
        #expect(try await FirestoreEmulatorAdmin.string("first_name", in: "profiles/\(avaUID)") == "Ava")

        try await services.savedSearches.deleteAccount(password: password)

        #expect(try await FirestoreEmulatorAdmin.string("first_name", in: "profiles/\(avaUID)") == "Former")
        #expect(try await FirestoreEmulatorAdmin.string("status", in: "listings/\(deskID.uuidString)") == "withdrawn")
        let offers = try await FirestoreEmulatorAdmin.stringFields(ofDocumentsIn: "offers")
        #expect(offers.first { $0["id"] == rugClaim.id.uuidString }?["status"] == "withdrawn")
        #expect(offers.first { $0["id"] == deskClaim.id.uuidString }?["status"] == "closed")
        #expect(offers.first { $0["id"] == lampClaim.id.uuidString }?["status"] == "accepted")
        #expect(try await !FirestoreEmulatorAdmin.stringFields(ofDocumentsIn: "saved_searches").contains { $0["user_id"] == avaUID })
        #expect(try await !FirestoreEmulatorAdmin.stringFields(ofDocumentsIn: "invites").contains { $0["inviter_id"] == avaUID })

        try await signIn(ben.email)
        #expect(try await !services.chats.chats().contains { $0.otherPerson.id == ava.profile.id })
        await #expect(throws: (any Error).self) {
            try await backend.publicProfiles.publicProfile(uid: avaUID)
        }
        try await backend.auth.signOut()
        #expect(try await backend.auth.signIn(email: ava.email, password: password) == .needsEmailVerification, "Ava's email starts a new account")
    }

    @Test func deletingPhotosRemovesTheUploads() async throws {
        _ = try await signUpStudent(firstName: "Ava")
        let listingID = UUID()
        let path = try await backend.listing.uploadPhoto(Data([0xFF, 0xD8, 0xFF]), listingID: listingID)
        #expect(try await FirestoreEmulatorAdmin.stringFields(ofDocumentsIn: "photos").contains { $0["listing_id"] == listingID.uuidString })

        try await backend.listing.deletePhotos(paths: [path])
        try await backend.listing.deletePhotos(paths: [path])

        #expect(try await !FirestoreEmulatorAdmin.stringFields(ofDocumentsIn: "photos").contains { $0["listing_id"] == listingID.uuidString })
    }

    /// The reply is the same whether or not the email has an account, so the screen can't be used to find out.
    @Test func passwordResetEmailsOnlyExistingAccounts() async throws {
        let email = try await signUpConfirmedStudent()
        try await backend.auth.signOut()
        let stranger = newCampusEmail()

        try await backend.auth.sendPasswordReset(email: email)
        try await backend.auth.sendPasswordReset(email: stranger)

        #expect(try await AuthEmulator.passwordResetLinks(sentTo: email).count == 1)
        #expect(try await AuthEmulator.passwordResetLinks(sentTo: stranger).isEmpty)
    }

    /// Ben saves a search; Ava's matching listing counts as new the next time he opens Saved searches.
    @Test func savedSearchCountsNewMatchingListings() async throws {
        let ben = try await signUpStudentWithEmail(firstName: "Ben")
        let word = "lamp\(UUID().uuidString.prefix(6).lowercased())"
        let services = AppServices.live(firebase: backend)
        let saved = try await services.savedSearches.saveSearch(FeedRequest(filters: FeedFilters(category: .decor), query: word))
        _ = try await signUpStudent(firstName: "Ava")
        _ = try await backend.listing.createListing(makeDraft(title: "Desk \(word)", category: .decor))
        _ = try await backend.listing.createListing(makeDraft(title: "Kettle \(word)", category: .appliances))
        try await signIn(ben.email)

        let searches = try await services.savedSearches.savedSearches()

        #expect(searches.map(\.id) == [saved.id])
        #expect(searches.first?.newMatchCount == 1)
        try await services.savedSearches.markSeen(id: saved.id)
        #expect(try await services.savedSearches.savedSearches().first?.newMatchCount == 0)
        try await services.savedSearches.deleteSavedSearch(id: saved.id)
        #expect(try await services.savedSearches.savedSearches().isEmpty)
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

    /// Every document in a top-level collection, with its string fields.
    static func stringFields(ofDocumentsIn collection: String) async throws -> [[String: String]] {
        let (data, _) = try await URLSession.shared.data(for: request(collection, query: "pageSize=1000"))
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let documents = body["documents"] as? [[String: Any]] ?? []
        return documents.map { document in
            let fields = document["fields"] as? [String: [String: Any]] ?? [:]
            return fields.compactMapValues { $0["stringValue"] as? String }
        }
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
