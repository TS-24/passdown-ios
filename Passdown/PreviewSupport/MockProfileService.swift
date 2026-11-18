import Foundation

/// In-memory profiles for previews and unit tests.
actor MockProfileService: ProfileServiceProtocol {
    private var profile: Profile?
    private var fetchError: Error?

    init(profile: Profile? = nil, fetchError: Error? = nil) {
        self.profile = profile
        self.fetchError = fetchError
    }

    func currentProfile() async throws -> Profile? {
        if let fetchError { throw fetchError }
        return profile
    }

    func completeProfile(firstName: String, lastInitial: String, classYear: Int?) async throws -> Profile {
        let completed = Profile(
            id: profile?.id ?? UUID(),
            campusID: profile?.campusID ?? PreviewData.campusID,
            role: .student,
            firstName: firstName,
            lastInitial: lastInitial,
            classYear: classYear,
            verification: .student
        )
        profile = completed
        return completed
    }
}
