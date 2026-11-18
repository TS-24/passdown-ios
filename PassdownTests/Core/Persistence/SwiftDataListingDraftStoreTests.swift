import Foundation
import SwiftData
import Testing
@testable import Passdown

@MainActor
struct SwiftDataListingDraftStoreTests {
    private func makeStore() throws -> SwiftDataListingDraftStore {
        let container = try ModelContainer(
            for: ListingDraftRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return SwiftDataListingDraftStore(container: container)
    }

    @Test func roundTripsDraftWithPhoto() throws {
        let store = try makeStore()
        var draft = ListingDraft()
        draft.title = "Desk lamp"
        draft.photoData = Data([1, 2, 3])
        draft.options = [.free, .trade]
        draft.step = .options

        store.save(draft, ownerID: PreviewData.jordanID)

        #expect(store.load(ownerID: PreviewData.jordanID) == draft)
    }

    @Test func keepsOneDraftPerOwner() throws {
        let store = try makeStore()
        var first = ListingDraft()
        first.title = "Lamp"
        var second = ListingDraft()
        second.title = "Rug"

        store.save(first, ownerID: PreviewData.jordanID)
        store.save(second, ownerID: PreviewData.jordanID)

        #expect(store.load(ownerID: PreviewData.jordanID)?.title == "Rug")
        #expect(store.load(ownerID: PreviewData.ava.id) == nil)
    }

    @Test func deleteRemovesDraft() throws {
        let store = try makeStore()
        store.save(ListingDraft(), ownerID: PreviewData.jordanID)

        store.delete(ownerID: PreviewData.jordanID)

        #expect(store.load(ownerID: PreviewData.jordanID) == nil)
    }
}
