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
        viewModel.setPhoto(Data([0xFF]))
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

        viewModel.setPhoto(Data([0xFF]))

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

    @Test func freeOnlyHidesPrice() {
        let viewModel = makeViewModel()

        viewModel.toggle(.free)

        #expect(!viewModel.showsPriceField)
        #expect(viewModel.errors(for: .options).isEmpty)
    }

    @Test func goingForwardSavesDraftAtNewStep() {
        let viewModel = makeViewModel()
        viewModel.setPhoto(Data([0xFF]))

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

        await viewModel.publish()

        #expect(viewModel.error == .publishFailed)
        #expect(viewModel.draft.uploadedPhotoPath != nil)
        #expect(await listingService.uploadCount == 1)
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

        viewModel.setPhoto(Data([0xFF]))

        #expect(viewModel.needsCloseConfirmation)
    }

    @Test func deadlinesAreLabeledInCampusTime() async {
        let viewModel = makeViewModel()

        await viewModel.loadCampus()

        #expect(viewModel.campusTimeZoneLabel == "ET")
    }
}
