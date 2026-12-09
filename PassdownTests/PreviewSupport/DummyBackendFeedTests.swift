import Foundation
import Testing
@testable import Passdown

struct DummyBackendFeedTests {
    private func allPages(_ backend: DummyBackend, request: FeedRequest = FeedRequest(limit: 100)) async throws -> [FeedListing] {
        try await backend.feed(request).items
    }

    @Test func feedIsNewestFirst() async throws {
        let items = try await allPages(DummyBackend())
        let dates = items.map(\.listing.createdAt)

        #expect(!items.isEmpty)
        #expect(dates == dates.sorted(by: >))
    }

    @Test func feedShowsOnlyActiveUnexpiredListings() async throws {
        let items = try await allPages(DummyBackend())
        let titles = Set(items.map(\.listing.title))

        #expect(items.allSatisfy { $0.listing.status == .active && !$0.listing.isExpired(now: .now) })
        #expect(!titles.contains("Microwave"))
        #expect(!titles.contains("Floor lamp"))
        #expect(!titles.contains(PreviewData.desk.title))
    }

    @Test func freeOnlyShowsFreeListings() async throws {
        let items = try await allPages(DummyBackend(), request: FeedRequest(filters: FeedFilters(maxPrice: 0), limit: 100))

        #expect(!items.isEmpty)
        #expect(items.allSatisfy { $0.listing.options.contains(.free) })
    }

    @Test func categoryFilterShowsThatCategory() async throws {
        let items = try await allPages(DummyBackend(), request: FeedRequest(filters: FeedFilters(category: .furniture), limit: 100))

        #expect(Set(items.map(\.listing.title)) == ["Rolling desk chair", "Storage ottoman", "Bookshelf, 4 shelves"])
    }

    /// The brief's futon search: a word plus Furniture, $40 or less, and Fair. Each filter alone can rule it out.
    @Test func searchTermCombinesWithCategoryPriceAndCondition() async throws {
        let backend = DummyBackend()
        let futon = try await backend.createListing(Self.futonDraft())

        func results(_ filters: FeedFilters) async throws -> [UUID] {
            try await allPages(backend, request: FeedRequest(filters: filters, query: "futon", limit: 100)).map(\.id)
        }

        #expect(try await results(FeedFilters(category: .furniture, maxPrice: 40, condition: .fair)) == [futon.id])
        #expect(try await results(FeedFilters(category: .furniture, maxPrice: 39, condition: .fair)).isEmpty)
        #expect(try await results(FeedFilters(category: .furniture, maxPrice: 40, condition: .good)).isEmpty)
        #expect(try await results(FeedFilters(category: .decor, maxPrice: 40, condition: .fair)).isEmpty)
    }

    /// Trade-only and bid-only listings have no cash price, so a price filter never treats them as free.
    @Test func priceFilterKeepsFreeAndSkipsListingsWithoutAPrice() async throws {
        let items = try await allPages(DummyBackend(), request: FeedRequest(filters: FeedFilters(maxPrice: 100), limit: 100))

        #expect(items.contains { $0.listing.title == "Rolling desk chair" })
        #expect(items.contains { $0.listing.priceState == .free })
        #expect(!items.contains { [.tradeOnly, .openToBids].contains($0.listing.priceState) })
    }

    private static func futonDraft() -> ListingDraft {
        var draft = ListingDraft()
        draft.photos = [DraftPhoto(uploadedPath: "seed/room.jpg")]
        draft.title = "Futon"
        draft.category = .furniture
        draft.condition = .fair
        draft.pickupAreaID = PreviewData.northCampus.id
        draft.options = [.sell, .trade]
        draft.priceDollars = 40
        draft.tradeInterests = "Computer accessories"
        draft.availableUntil = .now.addingTimeInterval(3 * 86_400)
        return draft
    }

    @Test func keywordMatchesTitleAndDescription() async throws {
        let backend = DummyBackend()
        let fridges = try await allPages(backend, request: FeedRequest(query: "fridge", limit: 100))
        let smooth = try await allPages(backend, request: FeedRequest(query: "SMOOTHLY", limit: 100))

        #expect(fridges.map(\.listing.title).contains("Mini fridge, 3.1 cu ft"))
        #expect(smooth.map(\.listing.title) == ["Rolling desk chair"])
    }

    @Test func keysetPaginationIsStable() async throws {
        let backend = DummyBackend()
        let everything = try await allPages(backend)
        let firstPage = try await backend.feed(FeedRequest(limit: 5))

        var draft = ListingDraft()
        draft.title = "Brand new listing"
        draft.options = [.free]
        draft.availableUntil = .now.addingTimeInterval(86_400)
        _ = try await backend.createListing(draft)

        let secondPage = try await backend.feed(FeedRequest(cursor: firstPage.nextCursor, limit: 100))
        let pagedIDs = (firstPage.items + secondPage.items).map(\.id)

        #expect(firstPage.nextCursor != nil)
        #expect(pagedIDs == everything.map(\.id))
        #expect(secondPage.nextCursor == nil)
    }

    @Test func listingByIDIncludesSeller() async throws {
        let item = try await DummyBackend().listing(id: DummySeed.Listings.chairID)

        #expect(item.seller.displayName == "Ella W.")
        #expect(item.coverPhotoURL != nil)
    }

    @Test func publicProfileCountsPassedDownListings() async throws {
        let profile = try await DummyBackend().publicProfile(userID: PreviewData.jordan.id)

        #expect(profile.user.displayName == "Jordan M.")
        #expect(profile.campusName == "Northlake University")
        #expect(profile.passedDownCount == 1)
    }
}

/// Sign-up accepts any school address for now, not just the seeded campus's domain.
struct DummyBackendSignUpTests {
    @Test(arguments: ["sam@stanford.edu", "Ava@Northlake.EDU", "lee@cs.uw.edu"])
    func anyNewEduEmailConfirmsThenSetsUpAProfile(email: String) async throws {
        let backend = DummyBackend()
        try await backend.signOut()

        #expect(try await backend.signIn(email: email, password: "password") == .needsEmailVerification)
        #expect(await backend.currentSession() == nil)
        #expect(try await backend.checkEmailVerification() == .signedIn(nil))
        #expect(await backend.currentSession() != nil)
    }

    @Test func seededStudentSignsStraightIn() async throws {
        let backend = DummyBackend()
        try await backend.signOut()

        let result = try await backend.signIn(email: "jordan@\(DummySeed.campusDomain)", password: "password")

        #expect(result == .signedIn(PreviewData.jordan))
    }

    @Test(arguments: ["ava@gmail.com", "ava@northlake.edu.com", "ava@edu"])
    func nonEduEmailIsRejected(email: String) async {
        await #expect(throws: AuthError.domainNotAllowed) {
            try await DummyBackend().signIn(email: email, password: "password")
        }
    }
}
