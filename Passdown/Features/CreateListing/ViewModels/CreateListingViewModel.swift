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
    @Published private(set) var photoURLs: [String: URL] = [:]

    let isEditing: Bool
    /// The edited listing's photos, which stay until the edit saves without them.
    private let savedPhotoPaths: Set<String>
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
        savedPhotoPaths = Set(listing?.photos.map(\.storagePath) ?? [])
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

    var remainingPhotoSlots: Int {
        ListingDraft.maxPhotoCount - draft.photos.count
    }

    var canAddPhotos: Bool {
        remainingPhotoSlots > 0
    }

    func thumbnailURL(for photo: DraftPhoto) -> URL? {
        photo.uploadedPath.flatMap { photoURLs[$0] }
    }

    /// Adds picked photos in order, dropping any past the limit.
    func addPhotos(_ photos: [Data]) {
        draft.photos += photos.prefix(remainingPhotoSlots).map { DraftPhoto(data: $0) }
    }

    func removePhoto(id: DraftPhoto.ID) {
        guard let index = draft.photos.firstIndex(where: { $0.id == id }) else { return }
        if let path = draft.photos.remove(at: index).uploadedPath {
            draft.removedPhotoPaths = (draft.removedPhotoPaths ?? []) + [path]
        }
    }

    /// Photos already on an edited listing have no bytes on device, so their thumbnails load from the server.
    func loadPhotoURLs() async {
        let paths = draft.photos.filter { $0.data == nil }.compactMap(\.uploadedPath)
        guard !paths.isEmpty else { return }
        do {
            photoURLs = try await listingService.photoURLs(for: paths)
        } catch {
            Logger.network.error("Loading the listing's photos failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    /// Free stands alone, so it and the other options lock each other out. A picked option can always be unpicked.
    func canSelect(_ option: ExchangeOption) -> Bool {
        draft.options.contains(option) || draft.options.allSatisfy { ($0 == .free) == (option == .free) }
    }

    func toggle(_ option: ExchangeOption) {
        if draft.options.contains(option) {
            draft.options.remove(option)
        } else if option == .free {
            draft.options = [.free]
        } else {
            draft.options.remove(.free)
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

    /// Throws away a new listing's draft, or an edit's unsaved changes, with the uploads no listing uses.
    func discard() async {
        if !isEditing { draftStore.delete(ownerID: ownerID) }
        let uploads = draft.photos.compactMap(\.uploadedPath) + (draft.removedPhotoPaths ?? [])
        await deletePhotos(uploads.filter { !savedPhotoPaths.contains($0) })
    }

    func publish() async {
        guard canPublish else { return }
        isPublishing = true
        defer { isPublishing = false }
        error = nil
        guard await uploadPhotosIfNeeded() else { return }
        do {
            publishedListing = isEditing
                ? try await listingService.updateListing(draft)
                : try await listingService.createListing(draft)
            if !isEditing { draftStore.delete(ownerID: ownerID) }
            await deletePhotos(draft.removedPhotoPaths ?? [])
        } catch {
            Logger.network.error("Publishing a listing failed: \(error.localizedDescription, privacy: .private)")
            self.error = .publishFailed
            saveDraft()
        }
    }

    /// Uploads once per photo, in order, saving after each; a retry skips the photos that already uploaded.
    private func uploadPhotosIfNeeded() async -> Bool {
        for photo in draft.photos where photo.uploadedPath == nil {
            guard let photoData = photo.data else { continue }
            do {
                let jpeg = try await imageProcessor.prepareForUpload(photoData)
                let path = try await listingService.uploadPhoto(jpeg, listingID: draft.listingID)
                if let index = draft.photos.firstIndex(where: { $0.id == photo.id }) {
                    draft.photos[index].uploadedPath = path
                }
                saveDraft()
            } catch {
                Logger.network.error("Photo upload failed: \(error.localizedDescription, privacy: .private)")
                self.error = .photoUploadFailed
                saveDraft()
                return false
            }
        }
        return true
    }

    /// After the listing or draft is settled, so a failure here only leaves an unused photo behind.
    private func deletePhotos(_ paths: [String]) async {
        guard !paths.isEmpty else { return }
        do {
            try await listingService.deletePhotos(paths: paths)
        } catch {
            Logger.network.error("Deleting unused photos failed: \(error.localizedDescription, privacy: .private)")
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
