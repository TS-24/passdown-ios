import Foundation
import Supabase

struct ProfileService: ProfileServiceProtocol {
    private let client: SupabaseClient

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
    }

    func currentProfile() async throws -> Profile? {
        guard let userID = client.auth.currentUser?.id else { return nil }
        return try await client.fetchProfile(userID: userID)
    }

    func completeProfile(firstName: String, lastInitial: String, classYear: Int?) async throws -> Profile {
        try await client
            .rpc("complete_profile", params: CompleteProfileParams(firstName: firstName, lastInitial: lastInitial, classYear: classYear))
            .execute()
            .value
    }
}

private struct CompleteProfileParams: Encodable, Sendable {
    let firstName: String
    let lastInitial: String
    let classYear: Int?

    enum CodingKeys: String, CodingKey {
        case firstName = "first_name"
        case lastInitial = "last_initial"
        case classYear = "class_year"
    }
}
