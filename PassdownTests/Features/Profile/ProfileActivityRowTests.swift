import Foundation
import Testing
@testable import Passdown

@MainActor
struct ProfileActivityRowTests {
    /// Profile's Activity row says how many offers wait on me, so they're found without an Activity tab.
    @Test func countsOffersWaitingOnMyResponse() async {
        let backend = DummyBackend()
        let viewModel = ProfileViewModel(
            user: UserSummary(PreviewData.jordan), profileService: backend, safetyService: backend,
            savedSearchService: backend, offerService: backend
        )

        await viewModel.load()

        #expect(viewModel.needsResponseCount == 5)
    }
}
