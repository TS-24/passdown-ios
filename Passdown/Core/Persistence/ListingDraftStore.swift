import Foundation
import OSLog
import SwiftData

@MainActor
protocol ListingDraftStoreProtocol {
    func load(ownerID: UUID) -> ListingDraft?
    func save(_ draft: ListingDraft, ownerID: UUID)
    func delete(ownerID: UUID)
}

enum PassdownModelContainer {
    static let shared: ModelContainer = {
        do {
            return try ModelContainer(for: ListingDraftRecord.self)
        } catch {
            // Drafts are a convenience; losing them on a broken store beats refusing to launch.
            Logger.persistence.fault("Opening the draft store failed, using memory: \(error.localizedDescription, privacy: .public)")
            do {
                return try ModelContainer(for: ListingDraftRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            } catch {
                fatalError("Could not create even an in-memory draft store: \(error)")
            }
        }
    }()
}

/// Keeps one listing draft per user in SwiftData. Photo bytes are stored outside the JSON payload.
@MainActor
final class SwiftDataListingDraftStore: ListingDraftStoreProtocol {
    // The context doesn't keep its container alive, so the store holds both.
    private let container: ModelContainer
    private let context: ModelContext

    init(container: ModelContainer = PassdownModelContainer.shared) {
        self.container = container
        context = container.mainContext
    }

    func load(ownerID: UUID) -> ListingDraft? {
        do {
            guard let record = try record(for: ownerID) else { return nil }
            var draft = try JSONDecoder().decode(ListingDraft.self, from: record.payload)
            let photoData = Dictionary(record.photos.map { ($0.photoID, $0.data) }) { first, _ in first }
            for index in draft.photos.indices {
                draft.photos[index].data = photoData[draft.photos[index].id]
            }
            return draft
        } catch {
            Logger.persistence.error("Loading the listing draft failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func save(_ draft: ListingDraft, ownerID: UUID) {
        do {
            var payloadDraft = draft
            for index in payloadDraft.photos.indices { payloadDraft.photos[index].data = nil }
            let payload = try JSONEncoder().encode(payloadDraft)
            let draftRecord: ListingDraftRecord
            if let existing = try record(for: ownerID) {
                existing.payload = payload
                existing.updatedAt = .now
                draftRecord = existing
            } else {
                draftRecord = ListingDraftRecord(ownerID: ownerID, payload: payload, updatedAt: .now)
                context.insert(draftRecord)
            }
            syncPhotos(of: draftRecord, with: draft.photos)
            try context.save()
        } catch {
            Logger.persistence.error("Saving the listing draft failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func delete(ownerID: UUID) {
        do {
            if let existing = try record(for: ownerID) {
                context.delete(existing)
                try context.save()
            }
        } catch {
            Logger.persistence.error("Deleting the listing draft failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Photos never change once picked, so only added ones are written and removed ones deleted.
    private func syncPhotos(of draftRecord: ListingDraftRecord, with photos: [DraftPhoto]) {
        let keptIDs = Set(photos.map(\.id))
        for stored in draftRecord.photos where !keptIDs.contains(stored.photoID) {
            context.delete(stored)
        }
        let storedIDs = Set(draftRecord.photos.map(\.photoID))
        for photo in photos where !storedIDs.contains(photo.id) {
            guard let data = photo.data else { continue }
            draftRecord.photos.append(ListingDraftPhotoRecord(photoID: photo.id, data: data))
        }
    }

    private func record(for ownerID: UUID) throws -> ListingDraftRecord? {
        var descriptor = FetchDescriptor<ListingDraftRecord>(predicate: #Predicate { $0.ownerID == ownerID })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
