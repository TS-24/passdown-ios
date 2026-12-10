import FirebaseAuth
import FirebaseFirestore
import Foundation
import OSLog

/// Listings, and their photos as JPEG bytes in `photos/{id}` documents (Cloud Storage needs the paid plan).
// Auth and Firestore are documented as thread-safe but not marked Sendable.
struct FirebaseListingService: ListingServiceProtocol, @unchecked Sendable {
    let auth: Auth
    let firestore: Firestore
    /// Photos never change once uploaded, so a downloaded copy is good forever.
    private static let photoCacheDirectory = URL.cachesDirectory.appending(path: "listing-photos", directoryHint: .isDirectory)

    func createListing(_ draft: ListingDraft) async throws -> Listing {
        let uid = try signedInUID()
        guard let campusID = try await firestore.document("profiles/\(uid)").getDocument().get("campus_id") as? String else {
            throw FirebaseServiceError.missingProfile
        }
        var fields = try Self.editableFields(of: draft)
        fields["id"] = draft.listingID.uuidString
        fields["owner_id"] = uid
        fields["campus_id"] = campusID
        fields["status"] = ListingStatus.active.rawValue
        // Community visibility stays off until community access ships; the rules enforce it too.
        fields["visibility"] = ListingVisibility.campusOnly.rawValue
        fields["created_at"] = FieldValue.serverTimestamp()
        let document = listingDocument(draft.listingID)
        try await document.setData(fields)
        return try await Self.listing(from: document.getDocument())
    }

    func updateListing(_ draft: ListingDraft) async throws -> Listing {
        let document = listingDocument(draft.listingID)
        try await document.updateData(Self.editableFields(of: draft))
        return try await Self.listing(from: document.getDocument())
    }

    func myListings() async throws -> [Listing] {
        let snapshot = try await firestore.collection("listings")
            .whereField("owner_id", isEqualTo: signedInUID())
            .order(by: "created_at", descending: true)
            .getDocuments()
        return try snapshot.documents.map(Self.listing(from:))
    }

    func uploadPhoto(_ data: Data, listingID: UUID) async throws -> String {
        let document = firestore.collection("photos").document()
        try await document.setData([
            "owner_id": signedInUID(),
            "listing_id": listingID.uuidString,
            "data": data,
            "created_at": FieldValue.serverTimestamp(),
        ])
        return document.path
    }

    func deletePhotos(paths: [String]) async throws {
        let batch = firestore.batch()
        // Paths come from the draft on this device, so only ever delete from the photos collection.
        for photoID in paths.compactMap(Self.photoID(inPath:)) {
            batch.deleteDocument(firestore.collection("photos").document(photoID))
        }
        try await batch.commit()
    }

    /// Downloads each photo once into Caches and returns file URLs, which `AsyncImage` loads like any other.
    /// Photos that fail to load are left out, so the rest still show.
    func photoURLs(for storagePaths: [String]) async throws -> [String: URL] {
        try await withThrowingTaskGroup(of: (String, URL?).self) { group in
            for path in Set(storagePaths) {
                group.addTask { (path, await cachedPhoto(at: path)) }
            }
            var urls: [String: URL] = [:]
            for try await (path, url) in group {
                urls[path] = url
            }
            return urls
        }
    }

    private func cachedPhoto(at path: String) async -> URL? {
        // Paths come from listing documents, so only ever read from the photos collection.
        guard let photoID = Self.photoID(inPath: path) else { return nil }
        let file = Self.photoCacheDirectory.appending(path: "\(photoID).jpg")
        if FileManager.default.fileExists(atPath: file.path()) { return file }
        do {
            guard let data = try await firestore.document(path).getDocument().get("data") as? Data else {
                throw FirebaseServiceError.malformedDocument
            }
            try FileManager.default.createDirectory(at: Self.photoCacheDirectory, withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
            return file
        } catch {
            Logger.network.error("Loading a listing photo failed: \(error.localizedDescription, privacy: .private)")
            return nil
        }
    }

    private static func photoID(inPath path: String) -> String? {
        let components = path.split(separator: "/")
        guard components.count == 2, components[0] == "photos" else { return nil }
        return String(components[1])
    }

    private func signedInUID() throws -> String {
        guard let uid = auth.currentUser?.uid else { throw FirebaseServiceError.notSignedIn }
        return uid
    }

    private func listingDocument(_ id: UUID) -> DocumentReference {
        firestore.document("listings/\(id.uuidString)")
    }

    /// The fields the owner sets, the same on create and update. Empty optionals are written as
    /// null so an edit clears them.
    private static func editableFields(of draft: ListingDraft) throws -> [String: Any] {
        guard let category = draft.category, let condition = draft.condition,
              let availableUntil = draft.availableUntil, let pickupAreaID = draft.pickupAreaID else {
            throw ListingDraftError.incomplete
        }
        let tradeInterests = draft.tradeInterests?.trimmingCharacters(in: .whitespacesAndNewlines)
        return [
            "title": draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            "description": draft.description,
            "category": category.rawValue,
            "condition": condition.rawValue,
            "options": draft.options.sorted { $0.sortOrder < $1.sortOrder }.map(\.rawValue),
            "price_dollars": draft.priceDollars.map { $0 as Any } ?? NSNull(),
            "bid_deadline": draft.bidDeadline.map { $0 as Any } ?? NSNull(),
            "available_until": availableUntil,
            "pickup_area_id": pickupAreaID.uuidString,
            "trade_interests": tradeInterests.flatMap { $0.isEmpty ? nil : $0 as Any } ?? NSNull(),
            "listing_photos": draft.uploadedPhotos.map { ["storage_path": $0.storagePath, "position": $0.position] },
        ]
    }

    static func listing(from snapshot: DocumentSnapshot) throws -> Listing {
        guard let ownerUID = snapshot.get("owner_id") as? String else { throw FirebaseServiceError.malformedDocument }
        return try snapshot.decoded(as: Listing.self, replacing: [
            "id": snapshot.documentID,
            "owner_id": UUID(firebaseUID: ownerUID).uuidString,
        ])
    }
}

enum ListingDraftError: Error {
    /// Publish validates the draft first, so this only guards against a caller skipping that.
    case incomplete
}
