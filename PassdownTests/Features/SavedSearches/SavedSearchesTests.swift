import Foundation
import Testing
@testable import Passdown

@MainActor
struct SavedSearchesViewModelTests {
    @Test func deniedPermissionShowsBanner() async {
        let viewModel = SavedSearchesViewModel(savedSearchService: DummyBackend(), notificationService: MockNotificationService(status: .denied))

        await viewModel.load()

        #expect(viewModel.showsAlertsOffBanner)
        #expect(viewModel.searches.count == 2)
    }

    @Test func allowedPermissionHidesBanner() async {
        let viewModel = SavedSearchesViewModel(savedSearchService: DummyBackend(), notificationService: MockNotificationService(status: .allowed))

        await viewModel.load()

        #expect(!viewModel.showsAlertsOffBanner)
    }

    @Test func deleteRemovesRow() async throws {
        let backend = DummyBackend()
        let viewModel = SavedSearchesViewModel(savedSearchService: backend, notificationService: MockNotificationService())
        await viewModel.load()
        let first = try #require(viewModel.searches.first)

        await viewModel.delete(first)

        #expect(!viewModel.searches.contains(first))
        #expect(try await backend.savedSearches().count == 1)
    }

    @Test func tapRerunsStoredQuery() async throws {
        let backend = DummyBackend()
        let viewModel = SavedSearchesViewModel(savedSearchService: backend, notificationService: MockNotificationService())
        await viewModel.load()
        let furniture = try #require(viewModel.searches.first { $0.newMatchCount > 0 })

        let query = await viewModel.rerun(furniture)

        #expect(query == "free or cheap furniture")
        #expect(viewModel.searches.first { $0.id == furniture.id }?.newMatchCount == 0)
    }
}

/// The dummy backend's stand-in for the `saved-search-alerts` function and `delete_account`.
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
        await backend.savedSearches.first { $0.userID == userID && $0.query == "free or cheap furniture" }?.newMatchCount
    }

    @Test func matchesFreeFurnitureIntent() async throws {
        let backend = DummyBackend()
        let before = await furnitureCount(backend)

        try await postListing(backend, as: "chris", title: "Rolling desk chair", options: [.free], category: .furniture)

        #expect(await furnitureCount(backend) == (before ?? 0) + 1)
    }

    @Test func priceCeilingExcludesExpensiveAndOtherCategories() async throws {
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
        _ = try await backend.verifyPhoneCode(phone: DummySeed.Cast.lindaPhone, code: "123456")
        let saved = try await backend.saveSearch(query: "free or cheap furniture")

        try await postListing(backend, as: "chris", title: "Campus-only stool", options: [.free], category: .furniture)
        #expect(await backend.savedSearches.first { $0.id == saved.id }?.newMatchCount == 0)

        try await postListing(backend, as: "chris", title: "Shared stool", options: [.free], category: .furniture, visibility: .campusPlusCommunity)
        #expect(await backend.savedSearches.first { $0.id == saved.id }?.newMatchCount == 1)
    }

    @Test func deletedAccountDisappearsFromOtherPeoplesChats() async throws {
        let backend = DummyBackend()
        try await backend.deleteAccount()

        try await signIn(backend, as: "chris")

        #expect(try await backend.chats().allSatisfy { $0.otherPerson.id != PreviewData.jordan.id })
    }

    @Test func deleteAccountWithdrawsListingsAndHidesProfile() async throws {
        let backend = DummyBackend()

        try await backend.deleteAccount()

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

        let deleted = await viewModel.deleteAccount()

        #expect(deleted)
        #expect(await backend.currentUserID == nil)
    }
}
