import Foundation

/// The public slice of a profile that other people see next to a listing, offer, or chat.
struct UserSummary: Codable, Identifiable, Sendable, Hashable {
    let id: UUID
    let firstName: String
    let lastInitial: String
    let verification: VerificationLevel
    var classYear: Int?
    /// Average stars from completed exchanges, or nil while they're new.
    var rating: Double?
    /// They deleted their account. Only an exchange already under way still shows them.
    var isDeleted = false

    enum CodingKeys: String, CodingKey {
        case id
        case firstName = "first_name"
        case lastInitial = "last_initial"
        case verification
        case classYear = "class_year"
    }

    /// "Jordan M." Names are user data, so this is a format rather than a localized string.
    var displayName: String {
        guard !isDeleted else { return String(localized: "Former member") }
        return "\(firstName) \(lastInitial)."
    }

    var initials: String {
        "\(firstName.prefix(1))\(lastInitial.prefix(1))".uppercased()
    }
}

extension UserSummary {
    init(_ profile: Profile) {
        self.init(
            id: profile.id,
            firstName: profile.firstName,
            lastInitial: profile.lastInitial,
            verification: VerificationLevel(profile.verification),
            classYear: profile.classYear,
            isDeleted: profile.deletedAt != nil
        )
    }
}

extension VerificationLevel {
    init(_ verification: Profile.Verification) {
        switch verification {
        case .student: self = .student
        case .community: self = .community
        case .pending, .failed, .unverified: self = .unverified
        }
    }
}

/// Someone's public profile page.
struct PublicProfile: Sendable, Hashable {
    let user: UserSummary
    let campusName: String
    let exchangeCount: Int
    let passedDownCount: Int
    var rating: Double?
    var ratingCount = 0
}

extension Optional where Wrapped == Double {
    /// "4.9" or "New", as profiles and offer cards show it.
    var ratingText: String {
        guard let self else { return String(localized: "New") }
        return self.formatted(.number.precision(.fractionLength(1)))
    }
}
