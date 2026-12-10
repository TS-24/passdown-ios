import Foundation
import Testing
@testable import Passdown

@MainActor
struct SavedSearchesViewModelTests {
    @Test func loadListsSavedSearches() async {
        let viewModel = SavedSearchesViewModel(savedSearchService: DummyBackend())

        await viewModel.load()

        #expect(viewModel.searches.count == 2)
    }

    @Test func deleteRemovesRow() async throws {
        let backend = DummyBackend()
        let viewModel = SavedSearchesViewModel(savedSearchService: backend)
        await viewModel.load()
        let first = try #require(viewModel.searches.first)

        await viewModel.delete(first)

        #expect(!viewModel.searches.contains(first))
        #expect(try await backend.savedSearches().count == 1)
    }

    @Test func rerunClearsTheNewMatchCount() async throws {
        let backend = DummyBackend()
        let viewModel = SavedSearchesViewModel(savedSearchService: backend)
        await viewModel.load()
        let furniture = try #require(viewModel.searches.first { $0.newMatchCount > 0 })

        await viewModel.rerun(furniture)

        #expect(furniture.request == FeedRequest(filters: FeedFilters(category: .furniture, maxPrice: 20)))
        #expect(viewModel.searches.first { $0.id == furniture.id }?.newMatchCount == 0)
    }
}

/// Dummy mode counts a saved search's new matches as listings are posted.
struct DummyBackendSavedSearchTests {
    private func signIn(_ backend: DummyBackend, as name: String) async throws {
        _ = try await backend.signIn(email: "\(name)@\(DummySeed.campusDomain)", password: "password")
    }

    private func postListing(_ backend: DummyBackend, as name: String, title: String, options: Set<ExchangeOption>, category: ListingCategory, visibility: ListingVisibility = .campusOnly) async throws {
        try await signIn(backend, as: name)
        var draft = ListingDraft()
        draft.title = title
        draft.options = options
        draft.category = category
        draft.visibility = visibility
        draft.availableUntil = .now.addingTimeInterval(2 * 86_400)
        _ = try await backend.createListing(draft)
    }

    private func furnitureCount(_ backend: DummyBackend, for userID: UUID = PreviewData.jordan.id) async -> Int? {
        await backend.savedSearches.first { $0.userID == userID && $0.filters.category == .furniture }?.newMatchCount
    }

    @Test func countsNewListingsThatMatchTheWordsAndFilters() async throws {
        let backend = DummyBackend()
        let before = await furnitureCount(backend)

        try await postListing(backend, as: "chris", title: "Rolling desk chair", options: [.free], category: .furniture)

        #expect(await furnitureCount(backend) == (before ?? 0) + 1)
    }

    @Test func otherCategoriesDoNotCount() async throws {
        let backend = DummyBackend()
        let before = await furnitureCount(backend)

        try await postListing(backend, as: "chris", title: "Floor lamp", options: [.free], category: .decor)

        #expect(await furnitureCount(backend) == before)
    }

    @Test func savedSearchesAreOwnerOnly() async throws {
        let backend = DummyBackend()
        try await signIn(backend, as: "ella")

        #expect(try await backend.savedSearches().isEmpty)
    }

    @Test func skipsBlockedSellers() async throws {
        let backend = DummyBackend()
        try await backend.report(ReportDraft(targetUserID: DummySeed.Cast.chris.id, reason: .suspectedScam, alsoBlock: true))
        let before = await furnitureCount(backend)

        try await postListing(backend, as: "chris", title: "Futon", options: [.free], category: .furniture)

        #expect(await furnitureCount(backend) == before)
    }

    @Test func respectsCampusOnlyForCommunity() async throws {
        let backend = DummyBackend()
        _ = try await backend.signIn(email: DummySeed.Cast.lindaEmail, password: "correct horse")
        let saved = try await backend.saveSearch(FeedRequest(filters: FeedFilters(category: .furniture, maxPrice: 20)))

        try await postListing(backend, as: "chris", title: "Campus-only stool", options: [.free], category: .furniture)
        #expect(await backend.savedSearches.first { $0.id == saved.id }?.newMatchCount == 0)

        try await postListing(backend, as: "chris", title: "Shared stool", options: [.free], category: .furniture, visibility: .campusPlusCommunity)
        #expect(await backend.savedSearches.first { $0.id == saved.id }?.newMatchCount == 1)
    }

    @Test func deletedAccountDisappearsFromOtherPeoplesChats() async throws {
        let backend = DummyBackend()
        try await backend.deleteAccount(password: "correct horse")

        try await signIn(backend, as: "chris")

        #expect(try await backend.chats().allSatisfy { $0.otherPerson.id != PreviewData.jordan.id })
    }

    @Test func deleteAccountWithdrawsListingsAndHidesProfile() async throws {
        let backend = DummyBackend()

        try await backend.deleteAccount(password: "correct horse")

        #expect(await backend.currentUserID == nil)
        #expect(await backend.listings.filter { $0.ownerID == PreviewData.jordan.id && $0.status == .active }.isEmpty)
        await #expect(throws: DummyBackendError.notFound) {
            try await backend.publicProfile(userID: PreviewData.jordan.id)
        }
        let signedInAgain = try await backend.signIn(email: "jordan@\(DummySeed.campusDomain)", password: "password")
        #expect(signedInAgain == .needsEmailVerification, "The deleted account must sign up again")
        #expect(try await backend.checkEmailVerification() == .signedIn(nil), "The old profile must not come back")
    }
}

@MainActor
struct SaveAndDeleteTests {
    @Test func resultsCanSaveTheSearch() async throws {
        let backend = DummyBackend()
        let viewModel = SearchViewModel(query: "desk chair", searchService: backend, savedSearchService: backend)

        await viewModel.saveSearch()

        #expect(viewModel.isSaved)
        #expect(try await backend.savedSearches().contains { $0.query == "desk chair" })
    }

    @Test func deleteAccountFromProfile() async {
        let backend = DummyBackend()
        let viewModel = ProfileViewModel(user: UserSummary(PreviewData.jordan), profileService: backend, safetyService: backend, savedSearchService: backend, offerService: backend)

        let deleted = await viewModel.deleteAccount(password: "correct horse")

        #expect(deleted)
        #expect(await backend.currentUserID == nil)
    }

    @Test func wrongPasswordKeepsTheAccount() async {
        let backend = DummyBackend()
        let viewModel = ProfileViewModel(
            user: UserSummary(PreviewData.jordan), profileService: backend, safetyService: backend,
            savedSearchService: WrongPasswordSavedSearches(), offerService: backend
        )

        let deleted = await viewModel.deleteAccount(password: "not it")

        #expect(!deleted)
        #expect(viewModel.deleteAccountFailure == .wrongPassword)
        #expect(!viewModel.didFail, "A failed delete isn't a stats error")
    }

    @Test func deletedPeopleShowAsFormerMember() {
        var deleted = PreviewData.jordan
        deleted.deletedAt = .now

        #expect(UserSummary(deleted).displayName == "Former member")
        #expect(UserSummary(PreviewData.jordan).displayName == "Jordan M.")
    }
}

/// What live mode answers when the password is wrong.
private struct WrongPasswordSavedSearches: SavedSearchServiceProtocol {
    func savedSearches() async throws -> [SavedSearch] { [] }
    func saveSearch(_ request: FeedRequest) async throws -> SavedSearch { throw AuthError.unknown }
    func deleteSavedSearch(id: UUID) async throws {}
    func markSeen(id: UUID) async throws {}
    func deleteAccount(password: String) async throws { throw AuthError.wrongPassword }
}
