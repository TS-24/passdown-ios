import Foundation
import Supabase

enum ListingServiceError: Error {
    case notSignedIn
}

struct ListingService: ListingServiceProtocol {
    static let photoBucket = "listing-photos"
    static let listingColumns = "*, listing_photos(storage_path, position)"
    private static let photoURLLifetimeSeconds = 3_600

    private let client: SupabaseClient

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
    }

    func createListing(_ draft: ListingDraft) async throws -> Listing {
        try await client.rpc("create_listing", params: ListingParams(draft: draft))
            .select(Self.listingColumns)
            .execute()
            .value
    }

    func updateListing(_ draft: ListingDraft) async throws -> Listing {
        try await client.rpc("update_listing", params: ListingParams(draft: draft))
            .select(Self.listingColumns)
            .execute()
            .value
    }

    func myListings() async throws -> [Listing] {
        guard let userID = client.auth.currentUser?.id else { throw ListingServiceError.notSignedIn }
        return try await client.from("listings")
            .select(Self.listingColumns)
            .eq("owner_id", value: userID)
            .order("created_at", ascending: false)
            .execute()
            .value
    }

    func uploadPhoto(_ data: Data, listingID: UUID) async throws -> String {
        guard let userID = client.auth.currentUser?.id else { throw ListingServiceError.notSignedIn }
        // Storage policies key on the first folder matching auth.uid(), which Postgres prints lowercase.
        let path = "\(userID.uuidString.lowercased())/\(listingID.uuidString.lowercased())/\(UUID().uuidString.lowercased()).jpg"
        try await client.storage.from(Self.photoBucket).upload(
            path,
            data: data,
            options: FileOptions(contentType: "image/jpeg", upsert: true)
        )
        return path
    }

    func photoURLs(for storagePaths: [String]) async throws -> [String: URL] {
        guard !storagePaths.isEmpty else { return [:] }
        let results = try await client.storage.from(Self.photoBucket)
            .createSignedURLs(paths: storagePaths, expiresIn: Self.photoURLLifetimeSeconds)
        var urls: [String: URL] = [:]
        for case let .success(path, signedURL) in results {
            urls[path] = signedURL
        }
        return urls
    }
}

/// Arguments for create_listing / update_listing. Every key is sent, nulls included,
/// because PostgREST matches functions by their full parameter list.
private struct ListingParams: Encodable, Sendable {
    let draft: ListingDraft

    enum CodingKeys: String, CodingKey {
        case id, title, description, category, condition, options
        case priceDollars = "price_dollars"
        case bidDeadline = "bid_deadline"
        case availableUntil = "available_until"
        case pickupAreaID = "pickup_area_id"
        case photoPaths = "photo_paths"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(draft.listingID, forKey: .id)
        try container.encode(draft.title.trimmingCharacters(in: .whitespacesAndNewlines), forKey: .title)
        try container.encode(draft.description, forKey: .description)
        try container.encode(draft.category, forKey: .category)
        try container.encode(draft.condition, forKey: .condition)
        try container.encode(draft.options.sorted { $0.sortOrder < $1.sortOrder }, forKey: .options)
        try container.encode(draft.priceDollars, forKey: .priceDollars)
        try container.encode(draft.bidDeadline, forKey: .bidDeadline)
        try container.encode(draft.availableUntil, forKey: .availableUntil)
        try container.encode(draft.pickupAreaID, forKey: .pickupAreaID)
        try container.encode(draft.uploadedPhotoPath.map { [$0] }, forKey: .photoPaths)
    }
}

struct CampusService: CampusServiceProtocol {
    private let client: SupabaseClient

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
    }

    func currentCampus() async throws -> Campus {
        let campusID: UUID = try await client.rpc("current_campus_id").execute().value
        return try await client.from("campuses")
            .select("id, name, time_zone, campus_areas(id, name, lat, lng)")
            .eq("id", value: campusID)
            .single()
            .execute()
            .value
    }
}
