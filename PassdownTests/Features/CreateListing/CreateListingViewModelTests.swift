import Foundation
import Testing
@testable import Passdown

@MainActor
struct CreateListingViewModelTests {
    private let draftStore = InMemoryListingDraftStore()

    private func makeViewModel(listingService: MockListingService = MockListingService()) -> CreateListingViewModel {
        CreateListingViewModel(
            ownerID: PreviewData.jordanID,
            listingService: listingService,
            campusService: MockCampusService(),
            imageProcessor: PassthroughImageProcessor(),
            draftStore: draftStore,
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
    }

    private func completeFreeDraft(_ viewModel: CreateListingViewModel) {
        viewModel.addPhotos([Data([0xFF])])
        viewModel.draft.title = "Stackable storage bins"
        viewModel.draft.category = .storage
        viewModel.draft.pickupAreaID = PreviewData.westDorms.id
        viewModel.draft.condition = .likeNew
        viewModel.toggle(.free)
        viewModel.draft.availableUntil = Date(timeIntervalSince1970: 1_800_000_000 + 86_400)
    }

    @Test func continueDisabledUntilStepValid() {
        let viewModel = makeViewModel()
        #expect(viewModel.step == .photo)
        #expect(!viewModel.canContinue)

        viewModel.addPhotos([Data([0xFF])])

        #expect(viewModel.canContinue)
    }

    @Test func itemStepContinuesWithoutAPickupSpot() {
        let viewModel = makeViewModel()
        viewModel.draft.title = "Futon"
        viewModel.draft.category = .furniture
        viewModel.draft.step = .item

        #expect(viewModel.canContinue)
        #expect(viewModel.errors(for: .deadlines).contains(.missingPickupSpot))
    }

    @Test func deselectingSellClearsPriceError() {
        let viewModel = makeViewModel()

        viewModel.toggle(.sell)
        #expect(viewModel.errors(for: .options).contains(.missingPrice))
        #expect(viewModel.showsPriceField)

        viewModel.toggle(.sell)
        #expect(!viewModel.errors(for: .options).contains(.missingPrice))
        #expect(!viewModel.showsPriceField)
        #expect(viewModel.draft.priceDollars == nil)
    }

    @Test func pickingFreeClearsTheOtherOptions() {
        let viewModel = makeViewModel()
        viewModel.toggle(.sell)
        viewModel.priceText = "30"
        viewModel.toggle(.trade)

        viewModel.toggle(.free)

        #expect(viewModel.draft.options == [.free])
        #expect(viewModel.draft.priceDollars == nil)
    }

    @Test func pickingAnotherOptionClearsFree() {
        let viewModel = makeViewModel()
        viewModel.toggle(.free)

        viewModel.toggle(.trade)

        #expect(viewModel.draft.options == [.trade])
    }

    @Test func freeAndTheOtherOptionsLockEachOtherOut() {
        let viewModel = makeViewModel()
        #expect(ExchangeOption.allCases.allSatisfy { viewModel.canSelect($0) })

        viewModel.toggle(.free)
        #expect(viewModel.canSelect(.free))
        #expect(!viewModel.canSelect(.sell) && !viewModel.canSelect(.trade) && !viewModel.canSelect(.bid))

        viewModel.toggle(.free)
        viewModel.toggle(.sell)
        #expect(!viewModel.canSelect(.free))
        #expect(viewModel.canSelect(.trade) && viewModel.canSelect(.bid))
    }

    @Test func freeOnlyHidesPrice() {
        let viewModel = makeViewModel()

        viewModel.toggle(.free)

        #expect(!viewModel.showsPriceField)
        #expect(viewModel.errors(for: .options).isEmpty)
    }

    @Test func goingForwardSavesDraftAtNewStep() {
        let viewModel = makeViewModel()
        viewModel.addPhotos([Data([0xFF])])

        viewModel.goForward()

        #expect(viewModel.step == .item)
        #expect(draftStore.saved?.step == .item)
    }

    @Test func loadDraftRestoresSavedProgress() {
        var saved = ListingDraft()
        saved.title = "Desk lamp"
        saved.step = .details
        let store = InMemoryListingDraftStore(saved: saved)
        let viewModel = CreateListingViewModel(
            ownerID: PreviewData.jordanID,
            listingService: MockListingService(),
            campusService: MockCampusService(),
            imageProcessor: PassthroughImageProcessor(),
            draftStore: store
        )

        viewModel.loadDraft()

        #expect(viewModel.draft.title == "Desk lamp")
        #expect(viewModel.step == .details)
    }

    @Test func uploadFailureKeepsDraft() async {
        let viewModel = makeViewModel(listingService: MockListingService(uploadError: URLError(.notConnectedToInternet)))
        completeFreeDraft(viewModel)

        await viewModel.publish()

        #expect(viewModel.error == .photoUploadFailed)
        #expect(draftStore.saved != nil)
        #expect(viewModel.publishedListing == nil)
    }

    @Test func retryAfterUploadFailurePublishes() async {
        let listingService = MockListingService(uploadError: URLError(.notConnectedToInternet))
        let viewModel = makeViewModel(listingService: listingService)
        completeFreeDraft(viewModel)
        await viewModel.publish()

        await listingService.setUploadError(nil)
        await viewModel.publish()

        #expect(viewModel.error == nil)
        #expect(viewModel.publishedListing?.title == "Stackable storage bins")
        #expect(draftStore.saved == nil)
    }

    @Test func publishFailureAfterUploadDoesNotReupload() async {
        let listingService = MockListingService(createError: URLError(.timedOut))
        let viewModel = makeViewModel(listingService: listingService)
        completeFreeDraft(viewModel)
        viewModel.addPhotos([Data([2]), Data([3])])

        await viewModel.publish()
        await viewModel.publish()

        #expect(viewModel.error == .publishFailed)
        #expect(viewModel.draft.photos.allSatisfy { $0.uploadedPath != nil })
        #expect(await listingService.uploadCount == 3)
    }

    @Test func publishUploadsEveryPhotoInPickOrder() async throws {
        let listingService = MockListingService()
        let viewModel = makeViewModel(listingService: listingService)
        completeFreeDraft(viewModel)
        viewModel.addPhotos([Data([2]), Data([3])])

        await viewModel.publish()

        let photos = try #require(viewModel.publishedListing?.photos)
        #expect(photos.map(\.position) == [0, 1, 2])
        let files = try await listingService.photoURLs(for: photos.map(\.storagePath))
        let uploaded = try photos.map { try Data(contentsOf: #require(files[$0.storagePath])) }
        #expect(uploaded == [Data([0xFF]), Data([2]), Data([3])])
    }

    @Test func photosStopAtTwenty() {
        let viewModel = makeViewModel()

        viewModel.addPhotos((0..<25).map { Data([UInt8($0)]) })

        #expect(viewModel.draft.photos.map(\.data) == (0..<20).map { Data([UInt8($0)]) })
        #expect(viewModel.remainingPhotoSlots == 0)
    }

    @Test func removingAPhotoKeepsTheRestInOrder() {
        let viewModel = makeViewModel()
        viewModel.addPhotos([Data([1]), Data([2]), Data([3])])

        viewModel.removePhoto(id: viewModel.draft.photos[1].id)

        #expect(viewModel.draft.photos.map(\.data) == [Data([1]), Data([3])])
        #expect(viewModel.remainingPhotoSlots == 18)
    }

    @Test func editingKeepsEveryPhotoAndLoadsThem() async throws {
        let listingService = MockListingService()
        let paths = [
            try await listingService.uploadPhoto(Data([1]), listingID: UUID()),
            try await listingService.uploadPhoto(Data([2]), listingID: UUID()),
        ]
        var listing = Listing(draft: ListingDraft(), ownerID: PreviewData.jordanID)
        listing.photos = [ListingPhoto(storagePath: paths[1], position: 1), ListingPhoto(storagePath: paths[0], position: 0)]
        let viewModel = CreateListingViewModel(
            ownerID: PreviewData.jordanID,
            editing: listing,
            listingService: listingService,
            campusService: MockCampusService(),
            imageProcessor: PassthroughImageProcessor(),
            draftStore: draftStore
        )

        await viewModel.loadPhotoURLs()

        #expect(viewModel.draft.photos.map(\.uploadedPath) == paths)
        #expect(Set(viewModel.photoURLs.keys) == Set(paths))
    }

    @Test func priceTextKeepsDigitsOnly() {
        let viewModel = makeViewModel()
        viewModel.toggle(.sell)

        viewModel.priceText = "$3a0"

        #expect(viewModel.draft.priceDollars == 30)
        #expect(viewModel.priceText == "30")

        viewModel.priceText = ""

        #expect(viewModel.draft.priceDollars == nil)
    }

    @Test func untouchedDraftClosesWithoutAsking() {
        let viewModel = makeViewModel()
        #expect(!viewModel.needsCloseConfirmation)

        viewModel.addPhotos([Data([0xFF])])

        #expect(viewModel.needsCloseConfirmation)
    }

    @Test func deadlinesAreLabeledInCampusTime() async {
        let viewModel = makeViewModel()

        await viewModel.loadCampus()

        #expect(viewModel.campusTimeZoneLabel == "ET")
    }

    @Test func discardingANewDraftDeletesEveryUpload() async throws {
        let listingService = MockListingService(createError: URLError(.timedOut))
        let viewModel = makeViewModel(listingService: listingService)
        completeFreeDraft(viewModel)
        viewModel.addPhotos([Data([2]), Data([3])])
        await viewModel.publish()
        let uploaded = viewModel.draft.photos.compactMap(\.uploadedPath)
        viewModel.removePhoto(id: viewModel.draft.photos[1].id)

        await viewModel.discard()

        #expect(uploaded.count == 3)
        #expect(Set(await listingService.deletedPhotoPaths) == Set(uploaded))
        #expect(draftStore.saved == nil)
    }

    @Test func savingAnEditDeletesOnlyTheRemovedPhoto() async throws {
        let listingService = MockListingService()
        let viewModel = makeEditingViewModel(listingService: listingService)

        viewModel.removePhoto(id: viewModel.draft.photos[0].id)
        await viewModel.publish()

        #expect(viewModel.publishedListing != nil)
        #expect(await listingService.deletedPhotoPaths == ["photos/kept-0"])
    }

    @Test func closingAnEditKeepsTheListingsPhotos() async throws {
        let listingService = MockListingService()
        let viewModel = makeEditingViewModel(listingService: listingService)

        viewModel.removePhoto(id: viewModel.draft.photos[0].id)
        await viewModel.discard()

        #expect(await listingService.deletedPhotoPaths.isEmpty)
    }

    /// An active free listing with two photos, still within its pickup window at the test's clock.
    private func makeEditingViewModel(listingService: MockListingService) -> CreateListingViewModel {
        var listing = Listing(draft: ListingDraft(), ownerID: PreviewData.jordanID)
        listing.photos = [ListingPhoto(storagePath: "photos/kept-0", position: 0), ListingPhoto(storagePath: "photos/kept-1", position: 1)]
        let viewModel = CreateListingViewModel(
            ownerID: PreviewData.jordanID,
            editing: listing,
            listingService: listingService,
            campusService: MockCampusService(),
            imageProcessor: PassthroughImageProcessor(),
            draftStore: draftStore,
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
        viewModel.draft.title = "Stackable storage bins"
        viewModel.draft.category = .storage
        viewModel.draft.pickupAreaID = PreviewData.westDorms.id
        viewModel.draft.condition = .likeNew
        viewModel.toggle(.free)
        viewModel.draft.availableUntil = Date(timeIntervalSince1970: 1_800_000_000 + 86_400)
        return viewModel
    }
}
