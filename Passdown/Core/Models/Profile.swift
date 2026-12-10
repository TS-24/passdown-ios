import Foundation

struct Profile: Codable, Identifiable, Sendable, Equatable {
    enum Role: String, Codable, Sendable {
        case student, community
    }

    enum Verification: String, Codable, Sendable {
        case student, community, pending, failed, unverified
    }

    let id: UUID
    let campusID: UUID
    let role: Role
    var firstName: String
    var lastInitial: String
    var classYear: Int?
    let verification: Verification
    /// Set when the account was deleted; the name is cleared then too.
    var deletedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case campusID = "campus_id"
        case role
        case firstName = "first_name"
        case lastInitial = "last_initial"
        case classYear = "class_year"
        case verification
        case deletedAt = "deleted_at"
    }
}
