import Foundation
import Testing
@testable import Passdown

private let now = Date(timeIntervalSince1970: 1_800_000_000)

private func listing(_ options: [ExchangeOption], price: Int? = nil, bidDeadline: Date? = nil) -> Listing {
    Listing(
        id: UUID(), ownerID: UUID(), campusID: PreviewData.campusID, title: "Item", description: "",
        category: .other, condition: .good, options: options, priceDollars: price, bidDeadline: bidDeadline,
        availableUntil: now.addingTimeInterval(3 * 86_400), pickupAreaID: PreviewData.northCampus.id,
        visibility: .campusPlusCommunity, status: .active, createdAt: now, photos: []
    )
}

struct CommunityRulesTests {
    @Test func client_community_items_not_allowed() {
        let bid = listing([.trade, .bid])
        let errors = OfferRules.validate(
            OfferDraft(listingID: bid.id, kind: .offer, cashDollars: 5, itemIDs: [UUID()]),
            listing: bid, bidderID: UUID(), bidderRole: .community, bidderListings: [], now: now
        )
        #expect(errors.contains(.communityCashOnly))
    }

    @Test func communityGetsCashOnlyContents() {
        #expect(OfferRules.allowedContents(for: listing([.trade, .bid]), bidderRole: .community, now: now) == OfferContentRules(allowsItems: false, allowsCash: true, allowsCashOnly: true))
        #expect(OfferRules.allowedContents(for: listing([.trade]), bidderRole: .community, now: now) == OfferContentRules(allowsItems: false, allowsCash: false, allowsCashOnly: false))
    }

    @Test func communityCantOfferOnTradeOnly() {
        let actions = ListingActions.actions(for: listing([.trade]), viewerID: UUID(), viewerRole: .community, now: now)
        #expect(actions.actions.isEmpty)
    }

    @Test func communityCanClaimBuyAndBidCash() {
        let actions = ListingActions.actions(for: listing([.free, .sell, .bid], price: 15), viewerID: UUID(), viewerRole: .community, now: now)
        #expect(actions.actions == [.claim, .buy(15), .makeOffer])
    }

    @Test func studentsGetDiscoverAddProfileAndCommunityMembersCantAdd() {
        #expect(AppTab.tabs(for: .student) == [.discover, .add, .profile])
        #expect(AppTab.tabs(for: .community) == [.discover, .profile])
    }
}

/// Dana joins with Jordan's open invite and waits for a moderator.
private func joinWithOpenInvite(_ backend: DummyBackend) async throws {
    _ = try await backend.signUp(inviteCode: DummySeed.Invites.open, email: "dana@example.com", password: "correct horse")
    _ = try await backend.checkEmailVerification()
    _ = try await backend.completeCommunityProfile(inviteCode: DummySeed.Invites.open, firstName: "Dana", lastInitial: "K")
}

@MainActor
struct CommunityVerifyViewModelTests {
    private func makeViewModel(inviteCode: String = "") -> CommunityVerifyViewModel {
        let backend = DummyBackend()
        return CommunityVerifyViewModel(communityService: backend, authService: backend, inviteCode: inviteCode)
    }

    @Test func inviteCodeShowsWhoInvitedYou() async {
        let viewModel = makeViewModel()
        viewModel.inviteCode = " passdwn-234 "
        #expect(viewModel.canLookUpInvite)

        await viewModel.lookUpInvite()

        #expect(viewModel.step == .account)
        #expect(viewModel.invite == InvitePreview(code: "PASSDWN234", inviterName: "Jordan M.", campusName: "Northlake University"))
    }

    @Test func unknownCodeSaysSo() async {
        let viewModel = makeViewModel()
        viewModel.inviteCode = "ABCDEFGH23"

        await viewModel.lookUpInvite()

        #expect(viewModel.step == .invite)
        #expect(viewModel.error == .inviteNotFound)
    }

    @Test func inviteLinkLooksItselfUp() async {
        let viewModel = makeViewModel(inviteCode: DummySeed.Invites.open)

        await viewModel.lookUpLinkedInvite()

        #expect(viewModel.step == .account)
    }

    @Test func newMemberConfirmsEmailNamesThemselvesThenWaits() async {
        let viewModel = makeViewModel(inviteCode: DummySeed.Invites.open)
        await viewModel.lookUpInvite()
        viewModel.email = "Dana@Example.com"
        viewModel.password = "correct horse"

        await viewModel.createAccount()
        #expect(viewModel.step == .checkInbox)

        await viewModel.checkVerification()
        #expect(viewModel.step == .profile)

        viewModel.firstName = "Dana"
        viewModel.lastInitial = "k"
        await viewModel.saveProfile()
        #expect(viewModel.step == .pending)
        #expect(viewModel.profile?.verification == .pending)

        await viewModel.checkStatus()
        #expect(viewModel.step == .pending)
    }

    @Test func returnOnThePasswordSubmitsOnlyWhenTheFormIsReady() async {
        let viewModel = makeViewModel(inviteCode: DummySeed.Invites.open)
        await viewModel.lookUpInvite()
        viewModel.email = "dana@example.com"
        viewModel.password = "short"

        await viewModel.submitAccount()
        #expect(viewModel.step == .account)

        viewModel.password = "correct horse"
        await viewModel.submitAccount()
        #expect(viewModel.step == .checkInbox)
    }

    @Test func schoolEmailsSignUpAsStudents() async {
        let viewModel = makeViewModel(inviteCode: DummySeed.Invites.open)
        await viewModel.lookUpInvite()
        viewModel.email = "dana@northlake.edu"
        viewModel.password = "correct horse"

        await viewModel.createAccount()

        #expect(viewModel.step == .account)
        #expect(viewModel.error == .useStudentSignUp)
    }

    @Test func approvedMemberSignsInStraightToVerified() async {
        let viewModel = makeViewModel()
        viewModel.chooseSignIn()
        viewModel.email = DummySeed.Cast.lindaEmail
        viewModel.password = "correct horse"

        await viewModel.signIn()

        #expect(viewModel.step == .verified)
        #expect(viewModel.profile?.firstName == "Linda")
    }

    @Test func resumingAPendingMemberShowsTheWait() {
        let linda = DummySeed.Cast.linda
        let pending = Profile(id: linda.id, campusID: linda.campusID, role: .community, firstName: "Linda", lastInitial: "R", classYear: nil, verification: .pending)
        let backend = DummyBackend()

        let viewModel = CommunityVerifyViewModel(communityService: backend, authService: backend, resuming: pending)

        #expect(viewModel.step == .pending)
        #expect(viewModel.progressStep == 3)
    }
}

@MainActor
struct InviteViewModelTests {
    @Test func loadShowsInvitesAndWhatsLeftThisMonth() async {
        let viewModel = InviteViewModel(communityService: DummyBackend())

        await viewModel.load()

        #expect(viewModel.loadState == .loaded)
        #expect(viewModel.invites.map(\.code) == [DummySeed.Invites.open])
        #expect(viewModel.invites.first?.status == .waiting)
        #expect(viewModel.remainingThisMonth == 2)
    }

    @Test func eachInviteUsesOneOfTwo() async {
        let viewModel = InviteViewModel(communityService: DummyBackend())
        await viewModel.load()

        await viewModel.createInvite()
        #expect(viewModel.newInvite.map { Invite.isWellFormed($0.code) } == true)
        #expect(viewModel.remainingThisMonth == 1)

        await viewModel.createInvite()
        #expect(viewModel.remainingThisMonth == 0)
        #expect(!viewModel.canCreate)
        #expect(viewModel.invites.count == 3)
    }

    @Test func revokingRemovesAnUnusedInvite() async throws {
        let backend = DummyBackend()
        let viewModel = InviteViewModel(communityService: backend)
        await viewModel.load()

        await viewModel.revoke(try #require(viewModel.invites.first))

        #expect(viewModel.invites.isEmpty)
        #expect(try await backend.myInvites().invites.isEmpty)
    }

    @Test func aRedeemedInviteNamesWhoJoined() async throws {
        let backend = DummyBackend()
        try await joinWithOpenInvite(backend)
        _ = try await backend.signIn(email: "jordan@northlake.edu", password: "correct horse")
        let viewModel = InviteViewModel(communityService: backend)

        await viewModel.load()

        #expect(viewModel.invites.first?.status == .joined(name: "Dana K."))
    }
}

/// The dummy backend's copy of the plan's community RLS rules.
struct DummyBackendCommunityTests {
    private func signInAsLinda(_ backend: DummyBackend) async throws {
        _ = try await backend.signIn(email: DummySeed.Cast.lindaEmail, password: "correct horse")
    }

    @Test func communityCannotSeeCampusOnly() async throws {
        let backend = DummyBackend()
        try await signInAsLinda(backend)

        let titles = try await backend.feed(FeedRequest(limit: 100)).items.map(\.listing.title)

        #expect(!titles.contains("Area rug, 5x8"))
        await #expect(throws: DummyBackendError.notFound) {
            try await backend.listing(id: DummySeed.Listings.rugID)
        }
    }

    @Test func communitySeesShared() async throws {
        let backend = DummyBackend()
        try await signInAsLinda(backend)

        let items = try await backend.feed(FeedRequest(limit: 100)).items

        #expect(!items.isEmpty)
        #expect(items.allSatisfy { $0.listing.visibility == .campusPlusCommunity })
    }

    @Test func membersWaitingForApprovalSeeNothing() async throws {
        let backend = DummyBackend()
        try await joinWithOpenInvite(backend)

        #expect(try await backend.feed(FeedRequest(limit: 100)).items.isEmpty)
    }

    @Test func studentsGetTwoInvitesAMonth() async throws {
        let backend = DummyBackend()
        _ = try await backend.createInvite()
        _ = try await backend.createInvite()

        await #expect(throws: CommunityError.noInvitesLeft) {
            try await backend.createInvite()
        }
        #expect(try await backend.myInvites().remainingThisMonth == 0)
    }

    @Test func anInviteWorksOnce() async throws {
        let backend = DummyBackend()
        try await joinWithOpenInvite(backend)

        await #expect(throws: CommunityError.inviteUsed) {
            try await backend.invitePreview(code: DummySeed.Invites.open)
        }
    }

    @Test func communityMembersCantInvite() async throws {
        let backend = DummyBackend()
        try await signInAsLinda(backend)

        await #expect(throws: CommunityError.studentsOnly) {
            try await backend.createInvite()
        }
    }

    @Test func communityOfferCashOnly() async throws {
        let backend = DummyBackend()
        try await signInAsLinda(backend)

        let cash = try await backend.submitOffer(OfferDraft(listingID: DummySeed.Listings.smallFridgeID, kind: .buy, cashDollars: 20))
        #expect(cash.bidder.verification == .community)
        await #expect(throws: OfferError.self) {
            try await backend.submitOffer(OfferDraft(listingID: DummySeed.Listings.chairID, kind: .offer, itemIDs: [DummySeed.Listings.lampID]))
        }
    }

    @Test func communityCannotCreateListing() async throws {
        let backend = DummyBackend()
        try await signInAsLinda(backend)
        var draft = ListingDraft()
        draft.title = "Lamp"
        draft.options = [.free]

        await #expect(throws: CommunityError.studentsOnly) {
            try await backend.createListing(draft)
        }
    }

    @Test func sharedDraftKeepsItsVisibility() async throws {
        let backend = DummyBackend()
        var draft = ListingDraft()
        draft.title = "Plant stand"
        draft.options = [.free]
        draft.visibility = .campusPlusCommunity

        #expect(try await backend.createListing(draft).visibility == .campusPlusCommunity)
    }

    @Test func visibilityChangeClosesPendingCommunityOffers() async throws {
        let backend = DummyBackend()

        let updated = try await backend.setVisibility(.campusOnly, listingID: PreviewData.monitor.id)

        #expect(updated.visibility == .campusOnly)
        #expect(await backend.offers.first { $0.id == DummySeed.Offers.lindaCashOnMonitor }?.status == .closed)
    }
}

@MainActor
struct VisibilityViewModelTests {
    @Test func saveSwitchesVisibility() async throws {
        let backend = DummyBackend()
        let monitor = try await backend.listing(id: PreviewData.monitor.id)
        let viewModel = VisibilityViewModel(listing: monitor, communityService: backend)
        #expect(viewModel.selection == .campusPlusCommunity)
        #expect(!viewModel.hasChanges)

        viewModel.selection = .campusOnly
        await viewModel.save()

        #expect(viewModel.savedListing?.visibility == .campusOnly)
        #expect(try await backend.listing(id: PreviewData.monitor.id).listing.visibility == .campusOnly)
    }
}
