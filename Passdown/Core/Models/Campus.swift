import Foundation

struct CampusArea: Codable, Identifiable, Sendable, Hashable {
    let id: UUID
    let name: String
    let lat: Double
    let lng: Double
}

struct Campus: Codable, Identifiable, Sendable, Hashable {
    let id: UUID
    let name: String
    let timeZoneIdentifier: String
    var areas: [CampusArea]

    enum CodingKeys: String, CodingKey {
        case id, name
        case timeZoneIdentifier = "time_zone"
        case areas = "campus_areas"
    }

    var timeZone: TimeZone {
        TimeZone(identifier: timeZoneIdentifier) ?? .current
    }

    func area(withID id: UUID?) -> CampusArea? {
        areas.first { $0.id == id }
    }
}
