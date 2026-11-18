import Combine
import Foundation
import OSLog

/// Reports a person, and by default blocks them too.
@MainActor
final class ReportViewModel: ObservableObject {
    @Published var reason: ReportReason?
    @Published var details = ""
    @Published private(set) var isSending = false
    @Published private(set) var didFail = false
    @Published private(set) var sentReport: ReportDraft?

    let target: UserSummary
    let listingID: UUID?
    let chatID: UUID?
    private let safetyService: SafetyServiceProtocol

    init(target: UserSummary, listingID: UUID? = nil, chatID: UUID? = nil, safetyService: SafetyServiceProtocol) {
        self.target = target
        self.listingID = listingID
        self.chatID = chatID
        self.safetyService = safetyService
    }

    var canSend: Bool {
        reason != nil && !isSending
    }

    /// The primary action: Figma pairs every report with a block unless you choose otherwise.
    func sendAndBlock() async {
        await send(alsoBlock: true)
    }

    func sendWithoutBlocking() async {
        await send(alsoBlock: false)
    }

    private func send(alsoBlock: Bool) async {
        guard canSend, let reason else { return }
        isSending = true
        defer { isSending = false }
        didFail = false
        let draft = ReportDraft(targetUserID: target.id, listingID: listingID, chatID: chatID, reason: reason, details: details, alsoBlock: alsoBlock)
        do {
            try await safetyService.report(draft)
            sentReport = draft
        } catch {
            Logger.network.error("Sending a report failed: \(error.localizedDescription, privacy: .private)")
            didFail = true
        }
    }
}
