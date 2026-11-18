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

    @Test func communityFeedChips() {
        #expect(FeedFilter.chips(for: .community) == [.all, .free, .maxPrice(20), .category(.furniture)])
    }
}

@MainActor
struct CommunityVerifyViewModelTests {
    @Test func phoneStepValidatesUSNumber() {
        let viewModel = CommunityVerifyViewModel(communityService: DummyBackend())
        for valid in ["(555) 014-2186", "+1 555 014 2186", "5550142186"] {
            viewModel.phone = valid
            #expect(viewModel.isPhoneValid, "\(valid) should be valid")
        }
        for invalid in ["555-1234", "(155) 014-2186", "+44 20 7946 0958", ""] {
            viewModel.phone = invalid
            #expect(!viewModel.isPhoneValid, "\(invalid) should be invalid")
        }
    }

    @Test func newMemberGoesPhoneCodeProfileIdentity() async {
        let viewModel = CommunityVerifyViewModel(communityService: DummyBackend())
        viewModel.phone = "(617) 555-0199"
        await viewModel.sendCode()
        #expect(viewModel.step == .code)

        viewModel.code = "123456"
        await viewModel.verifyCode()
        #expect(viewModel.step == .profile)

        viewModel.firstName = "Dana"
        viewModel.lastInitial = "K"
        await viewModel.saveProfile()
        #expect(viewModel.step == .identity)
    }

    @Test func pendingStatusShowsCheckStatus() async {
        let backend = DummyBackend()
        let viewModel = CommunityVerifyViewModel(communityService: backend)
        await signUp(viewModel)

        await viewModel.completeIdentityCheck(.pending)
        #expect(viewModel.step == .pending)

        await viewModel.checkStatus()
        #expect(viewModel.step == .pending)
    }

    @Test func approvedShowsVerifiedAndDeclinedOffersRetry() async {
        let approved = CommunityVerifyViewModel(communityService: DummyBackend())
        await signUp(approved)
        await approved.completeIdentityCheck(.approved)
        #expect(approved.step == .verified)
        #expect(approved.profile?.verification == .community)

        let declined = CommunityVerifyViewModel(communityService: DummyBackend())
        await signUp(declined)
        await declined.completeIdentityCheck(.declined)
        #expect(declined.step == .failed)
    }

    @Test func existingVerifiedMemberSkipsToVerified() async {
        let viewModel = CommunityVerifyViewModel(communityService: DummyBackend())
        viewModel.phone = "(555) 014-2186"
        await viewModel.sendCode()
        viewModel.code = "123456"
        await viewModel.verifyCode()

        #expect(viewModel.step == .verified)
        #expect(viewModel.profile?.firstName == "Linda")
    }

    private func signUp(_ viewModel: CommunityVerifyViewModel) async {
        viewModel.phone = "(617) 555-0199"
        await viewModel.sendCode()
        viewModel.code = "123456"
        await viewModel.verifyCode()
        viewModel.firstName = "Dana"
        viewModel.lastInitial = "K"
        await viewModel.saveProfile()
    }
}

/// The dummy backend's copy of the plan's community RLS rules.
struct DummyBackendCommunityTests {
    private func signInAsLinda(_ backend: DummyBackend) async throws {
        _ = try await backend.verifyPhoneCode(phone: DummySeed.Cast.lindaPhone, code: "123456")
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

    @Test func unverifiedCommunitySeesNothing() async throws {
        let backend = DummyBackend()
        _ = try await backend.verifyPhoneCode(phone: "+16175550199", code: "123456")
        _ = try await backend.completeCommunityProfile(firstName: "Dana", lastInitial: "K")

        #expect(try await backend.feed(FeedRequest(limit: 100)).items.isEmpty)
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
