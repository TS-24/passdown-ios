import Foundation
import SwiftData
import Testing
@testable import Passdown

@MainActor
struct SwiftDataListingDraftStoreTests {
    private let container: ModelContainer

    init() throws {
        container = try ModelContainer(
            for: ListingDraftRecord.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    private func makeStore() throws -> SwiftDataListingDraftStore {
        SwiftDataListingDraftStore(container: container)
    }

    private func storedPhotoCount() throws -> Int {
        try container.mainContext.fetchCount(FetchDescriptor<ListingDraftPhotoRecord>())
    }

    @Test func roundTripsDraftWithPhotos() throws {
        let store = try makeStore()
        var draft = ListingDraft()
        draft.title = "Desk lamp"
        draft.photos = [DraftPhoto(data: Data([1, 2, 3]), uploadedPath: "photos/lamp"), DraftPhoto(data: Data([4, 5]))]
        draft.options = [.free, .trade]
        draft.step = .options

        store.save(draft, ownerID: PreviewData.jordanID)

        #expect(store.load(ownerID: PreviewData.jordanID) == draft)
    }

    @Test func removedPhotoIsDroppedOnSave() throws {
        let store = try makeStore()
        var draft = ListingDraft()
        draft.photos = [DraftPhoto(data: Data([1])), DraftPhoto(data: Data([2]))]
        store.save(draft, ownerID: PreviewData.jordanID)

        draft.photos.removeFirst()
        store.save(draft, ownerID: PreviewData.jordanID)

        #expect(store.load(ownerID: PreviewData.jordanID)?.photos == draft.photos)
        #expect(try storedPhotoCount() == 1)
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
        var draft = ListingDraft()
        draft.photos = [DraftPhoto(data: Data([1]))]
        store.save(draft, ownerID: PreviewData.jordanID)

        store.delete(ownerID: PreviewData.jordanID)

        #expect(store.load(ownerID: PreviewData.jordanID) == nil)
        #expect(try storedPhotoCount() == 0)
    }
}
