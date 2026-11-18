import Combine
import Foundation
import OSLog

enum CreateListingError: Error, Equatable {
    case photoUploadFailed, publishFailed, campusUnavailable
}

/// The five-step create (or edit) flow. The draft is saved on every step change and kept until publish succeeds.
@MainActor
final class CreateListingViewModel: ObservableObject {
    static let defaultAvailability: TimeInterval = 3 * 86_400
    static let defaultBidLeadTime: TimeInterval = 86_400

    @Published var draft: ListingDraft
    @Published private(set) var campus: Campus?
    @Published private(set) var error: CreateListingError?
    @Published private(set) var isPublishing = false
    @Published private(set) var publishedListing: Listing?

    let isEditing: Bool
    private let ownerID: UUID
    private let listingService: ListingServiceProtocol
    private let campusService: CampusServiceProtocol
    private let imageProcessor: ImageProcessingServiceProtocol
    private let draftStore: ListingDraftStoreProtocol
    private let now: () -> Date

    init(
        ownerID: UUID,
        editing listing: Listing? = nil,
        listingService: ListingServiceProtocol,
        campusService: CampusServiceProtocol,
        imageProcessor: ImageProcessingServiceProtocol,
        draftStore: ListingDraftStoreProtocol,
        now: @escaping () -> Date = Date.init
    ) {
        self.ownerID = ownerID
        self.isEditing = listing != nil
        self.listingService = listingService
        self.campusService = campusService
        self.imageProcessor = imageProcessor
        self.draftStore = draftStore
        self.now = now
        draft = listing.map(ListingDraft.init(editing:)) ?? ListingDraft()
    }

    var step: CreateListingStep { draft.step }

    var canContinue: Bool {
        errors(for: step).isEmpty
    }

    var canPublish: Bool {
        ListingValidator.validate(draft, now: now()).isEmpty && !isPublishing
    }

    var showsPriceField: Bool {
        draft.options.contains(.sell)
    }

    var showsBidDeadline: Bool {
        draft.options.contains(.bid)
    }

    var campusTimeZone: TimeZone {
        campus?.timeZone ?? .current
    }

    var earliestDeadline: Date {
        now()
    }

    /// The price field's text: digits only, so the number pad's paste menu can't sneak in "$" or letters.
    var priceText: String {
        get { draft.priceDollars.map(String.init) ?? "" }
        set { draft.priceDollars = Int(newValue.filter { ("0"..."9").contains($0) }) }
    }

    /// A new draft with nothing entered closes without asking whether to keep it.
    var needsCloseConfirmation: Bool {
        guard !isEditing else { return false }
        var untouched = ListingDraft()
        untouched.listingID = draft.listingID
        return draft != untouched
    }

    /// Short campus zone name, e.g. "ET", so deadlines never read as device time.
    var campusTimeZoneLabel: String {
        campusTimeZone.localizedName(for: .shortGeneric, locale: .current) ?? campusTimeZone.identifier
    }

    func errors(for step: CreateListingStep) -> [ListingValidationError] {
        ListingValidator.validate(draft, now: now()).filter { $0.step == step }
    }

    /// Restores an unfinished draft from a previous session. Editing never restores a stale draft.
    func loadDraft() {
        guard !isEditing, let saved = draftStore.load(ownerID: ownerID) else { return }
        draft = saved
    }

    func loadCampus() async {
        do {
            campus = try await campusService.currentCampus()
        } catch {
            Logger.network.error("Loading campus areas failed: \(error.localizedDescription, privacy: .private)")
            self.error = .campusUnavailable
        }
    }

    func setPhoto(_ data: Data) {
        draft.photoData = data
        draft.uploadedPhotoPath = nil
    }

    func toggle(_ option: ExchangeOption) {
        if draft.options.contains(option) {
            draft.options.remove(option)
        } else {
            draft.options.insert(option)
        }
        if !draft.options.contains(.sell) { draft.priceDollars = nil }
        if !draft.options.contains(.bid) { draft.bidDeadline = nil }
    }

    func goForward() {
        guard canContinue, let next = step.next else { return }
        if next == .deadlines { applyDefaultDeadlines() }
        draft.step = next
        saveDraft()
    }

    func goBack() {
        guard let previous = step.previous else { return }
        draft.step = previous
        saveDraft()
    }

    func saveDraft() {
        guard !isEditing else { return }
        draftStore.save(draft, ownerID: ownerID)
    }

    func discardDraft() {
        draftStore.delete(ownerID: ownerID)
    }

    func publish() async {
        guard canPublish else { return }
        isPublishing = true
        defer { isPublishing = false }
        error = nil
        guard await uploadPhotoIfNeeded() else { return }
        do {
            publishedListing = isEditing
                ? try await listingService.updateListing(draft)
                : try await listingService.createListing(draft)
            if !isEditing { draftStore.delete(ownerID: ownerID) }
        } catch {
            Logger.network.error("Publishing a listing failed: \(error.localizedDescription, privacy: .private)")
            self.error = .publishFailed
            saveDraft()
        }
    }

    /// Uploads once per photo; a retry after a failed insert reuses the stored path.
    private func uploadPhotoIfNeeded() async -> Bool {
        guard draft.uploadedPhotoPath == nil, let photoData = draft.photoData else { return true }
        do {
            let jpeg = try await imageProcessor.prepareForUpload(photoData)
            draft.uploadedPhotoPath = try await listingService.uploadPhoto(jpeg, listingID: draft.listingID)
            saveDraft()
            return true
        } catch {
            Logger.network.error("Photo upload failed: \(error.localizedDescription, privacy: .private)")
            self.error = .photoUploadFailed
            saveDraft()
            return false
        }
    }

    private func applyDefaultDeadlines() {
        if draft.availableUntil == nil {
            draft.availableUntil = now().addingTimeInterval(Self.defaultAvailability)
        }
        if showsBidDeadline, draft.bidDeadline == nil, let availableUntil = draft.availableUntil {
            draft.bidDeadline = availableUntil.addingTimeInterval(-Self.defaultBidLeadTime)
        }
    }
}
