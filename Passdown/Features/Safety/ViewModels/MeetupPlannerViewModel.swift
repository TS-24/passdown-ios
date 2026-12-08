import Combine
import Foundation
import OSLog

/// Picks a suggested public spot and a time, then proposes it in the chat or shares it with a friend.
@MainActor
final class MeetupPlannerViewModel: ObservableObject {
    @Published private(set) var spots: [MeetupSpot] = []
    @Published var selectedSpotID: UUID?
    @Published var time: Date
    @Published private(set) var meetup: Meetup?
    @Published private(set) var isSending = false
    @Published private(set) var didFail = false

    let chat: ChatSummary
    let campusTimeZone: TimeZone
    private let safetyService: SafetyServiceProtocol
    private let now: () -> Date

    init(chat: ChatSummary, campusTimeZone: TimeZone, safetyService: SafetyServiceProtocol, now: @escaping () -> Date = Date.init) {
        self.chat = chat
        self.campusTimeZone = campusTimeZone
        self.safetyService = safetyService
        self.now = now
        time = Self.nextWholeHour(after: now())
    }

    var selectedSpot: MeetupSpot? {
        spots.first { $0.id == selectedSpotID }
    }

    var canPropose: Bool {
        selectedSpot != nil && time > now() && !isSending
    }

    /// Exactly the place, the time, and the other person's first name, per the description.
    var shareText: String {
        guard let spot = selectedSpot else { return "" }
        let formatter = DeadlineFormatter(timeZone: campusTimeZone)
        return String(localized: "Meeting \(chat.otherPerson.firstName) at \(spot.name), \(formatter.dayText(time)) at \(formatter.timeText(time)).")
    }

    func load() async {
        do {
            spots = try await safetyService.meetupSpots()
            meetup = try await safetyService.meetup(chatID: chat.chat.id)
            selectedSpotID = selectedSpotID ?? meetup?.spotID ?? spots.first?.id
        } catch {
            Logger.network.error("Loading meetup spots failed: \(error.localizedDescription, privacy: .private)")
            didFail = true
        }
    }

    func propose() async {
        guard canPropose, let spotID = selectedSpotID else { return }
        isSending = true
        defer { isSending = false }
        didFail = false
        do {
            meetup = try await safetyService.proposeMeetup(chatID: chat.chat.id, spotID: spotID, at: time)
        } catch {
            Logger.network.error("Proposing a meetup failed: \(error.localizedDescription, privacy: .private)")
            didFail = true
        }
    }

    private static func nextWholeHour(after date: Date) -> Date {
        let calendar = Calendar.current
        let hourStart = calendar.dateInterval(of: .hour, for: date)?.start ?? date
        return calendar.date(byAdding: .hour, value: 1, to: hourStart) ?? date
    }
}
