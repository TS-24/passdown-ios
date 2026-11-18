import Foundation

protocol ProfileServiceProtocol: Sendable {
    func currentProfile() async throws -> Profile?
    func completeProfile(firstName: String, lastInitial: String, classYear: Int?) async throws -> Profile
}
