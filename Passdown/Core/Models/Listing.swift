import Foundation

enum ListingCategory: String, CaseIterable, Codable, Sendable, Hashable {
    case appliances, furniture, storage, textbooks, electronics, decor, clothing, other

    var displayName: LocalizedStringResource {
        switch self {
        case .appliances: "Appliances"
        case .furniture: "Furniture"
        case .storage: "Storage"
        case .textbooks: "Textbooks"
        case .electronics: "Electronics"
        case .decor: "Decor"
        case .clothing: "Clothing"
        case .other: "Other"
        }
    }

    var systemImage: String {
        switch self {
        case .appliances: "refrigerator"
        case .furniture: "chair.lounge"
        case .storage: "shippingbox"
        case .textbooks: "books.vertical"
        case .electronics: "desktopcomputer"
        case .decor: "lamp.table"
        case .clothing: "tshirt"
        case .other: "square.grid.2x2"
        }
    }
}

enum ItemCondition: String, CaseIterable, Codable, Sendable, Hashable {
    case likeNew = "like_new"
    case good, fair

    var displayName: LocalizedStringResource {
        switch self {
        case .likeNew: "Like new"
        case .good: "Good"
        case .fair: "Fair"
        }
    }
}

enum ListingStatus: String, Codable, Sendable, Hashable {
    case active, reserved
    case passedDown = "passed_down"
    case withdrawn
}

enum ListingVisibility: String, Codable, Sendable, Hashable {
    case campusOnly = "campus_only"
    case campusPlusCommunity = "campus_plus_community"
}

struct ListingPhoto: Codable, Sendable, Hashable {
    let storagePath: String
    let position: Int

    enum CodingKeys: String, CodingKey {
        case storagePath = "storage_path"
        case position
    }
}

extension ListingCategory {
    /// Words that point at a category, so "fridge" also finds "refrigerator" and anything in Appliances.
    var vocabulary: Set<String> {
        switch self {
        case .appliances: ["fridge", "refrigerator", "microwave", "kettle", "appliance", "appliances", "minifridge"]
        case .furniture: ["chair", "desk", "shelf", "bookshelf", "couch", "furniture", "ottoman", "table", "sit"]
        case .storage: ["bin", "bins", "storage", "organizer", "caddy", "box"]
        case .textbooks: ["book", "books", "textbook", "textbooks"]
        case .electronics: ["monitor", "laptop", "fan", "tech", "electronics", "speaker", "charger"]
        case .decor: ["lamp", "lighting", "light", "rug", "decor", "poster", "cushion"]
        case .clothing: ["clothes", "clothing", "shirt", "jacket", "coat", "hoodie", "sweater", "jeans", "shoes", "dress"]
        case .other: []
        }
    }
}

struct Listing: Codable, Identifiable, Sendable, Hashable {
    let id: UUID
    let ownerID: UUID
    let campusID: UUID
    var title: String
    var description: String
    var category: ListingCategory
    var condition: ItemCondition
    var options: [ExchangeOption]
    var priceDollars: Int?
    var bidDeadline: Date?
    var availableUntil: Date
    var pickupAreaID: UUID
    var visibility: ListingVisibility
    var status: ListingStatus
    let createdAt: Date
    var photos: [ListingPhoto]
    /// "What would you take in trade?", shown when Trade or Bid is offered.
    var tradeInterests: String?

    enum CodingKeys: String, CodingKey {
        case id
        case ownerID = "owner_id"
        case campusID = "campus_id"
        case title, description, category, condition, options
        case priceDollars = "price_dollars"
        case bidDeadline = "bid_deadline"
        case availableUntil = "available_until"
        case pickupAreaID = "pickup_area_id"
        case visibility, status
        case createdAt = "created_at"
        case photos = "listing_photos"
        case tradeInterests = "trade_interests"
    }

    /// Options in display order (Free first).
    var sortedOptions: [ExchangeOption] {
        options.sorted { $0.sortOrder < $1.sortOrder }
    }

    var coverPhotoPath: String? {
        orderedPhotoPaths.first
    }

    /// In the order the seller arranged them.
    var orderedPhotoPaths: [String] {
        photos.sorted { $0.position < $1.position }.map(\.storagePath)
    }

    /// Listings past "available until" are expired without any status change on the server.
    func isExpired(now: Date) -> Bool {
        availableUntil <= now
    }
}
