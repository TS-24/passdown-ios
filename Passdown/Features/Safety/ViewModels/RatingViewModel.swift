import Combine
import Foundation
import OSLog

/// Rates the other person after a passed-down exchange: stars required, feedback optional.
@MainActor
final class RatingViewModel: ObservableObject {
    @Published var stars = 0
    @Published var feedback = ""
    @Published private(set) var isPublishing = false
    @Published private(set) var error: SafetyError?
    @Published private(set) var updatedProfile: PublicProfile?

    let exchange: OfferSummary
    let ratee: UserSummary
    private let safetyService: SafetyServiceProtocol

    init(exchange: OfferSummary, ratee: UserSummary, safetyService: SafetyServiceProtocol) {
        self.exchange = exchange
        self.ratee = ratee
        self.safetyService = safetyService
    }

    var canPublish: Bool {
        Rating.starRange.contains(stars) && feedback.count <= Rating.maxFeedbackLength && !isPublishing
    }

    func publish() async {
        guard canPublish else { return }
        isPublishing = true
        defer { isPublishing = false }
        error = nil
        do {
            updatedProfile = try await safetyService.rate(
                offerID: exchange.id, stars: stars, feedback: feedback.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        } catch let safetyError as SafetyError {
            error = safetyError
        } catch {
            Logger.network.error("Publishing a rating failed: \(error.localizedDescription, privacy: .private)")
            self.error = .ratingNotAllowed
        }
    }
}
