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

/// Keeps one listing draft per user in SwiftData. The photo is stored outside the JSON payload.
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
            draft.photoData = record.photoData
            return draft
        } catch {
            Logger.persistence.error("Loading the listing draft failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    func save(_ draft: ListingDraft, ownerID: UUID) {
        do {
            var payloadDraft = draft
            payloadDraft.photoData = nil
            let payload = try JSONEncoder().encode(payloadDraft)
            if let existing = try record(for: ownerID) {
                existing.payload = payload
                existing.photoData = draft.photoData
                existing.updatedAt = .now
            } else {
                context.insert(ListingDraftRecord(ownerID: ownerID, payload: payload, photoData: draft.photoData, updatedAt: .now))
            }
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

    private func record(for ownerID: UUID) throws -> ListingDraftRecord? {
        var descriptor = FetchDescriptor<ListingDraftRecord>(predicate: #Predicate { $0.ownerID == ownerID })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
