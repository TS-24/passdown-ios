import Combine
import Foundation
import OSLog

/// One chat after an accepted offer: messages streamed in order, and a composer that keeps failed text.
@MainActor
final class ChatViewModel: ObservableObject {
    @Published private(set) var messages: [Message] = []
    @Published var draft = ""
    @Published private(set) var didFailToSend = false
    @Published private(set) var isSending = false
    @Published private(set) var isDisconnected = false
    @Published private(set) var meetup: Meetup?
    @Published private(set) var meetupSpot: MeetupSpot?

    let summary: ChatSummary
    let viewerID: UUID
    private let chatService: ChatServiceProtocol
    private let safetyService: SafetyServiceProtocol
    private let now: () -> Date

    init(summary: ChatSummary, viewerID: UUID, chatService: ChatServiceProtocol, safetyService: SafetyServiceProtocol, now: @escaping () -> Date = Date.init) {
        self.summary = summary
        self.viewerID = viewerID
        self.chatService = chatService
        self.safetyService = safetyService
        self.now = now
    }

    /// The other person still has to answer a proposal I didn't make.
    var canRespondToMeetup: Bool {
        meetup?.status == .proposed && meetup?.proposedBy != viewerID
    }

    func refreshMeetup() async {
        do {
            meetup = try await safetyService.meetup(chatID: summary.chat.id)
            let spots = try await safetyService.meetupSpots()
            meetupSpot = spots.first { $0.id == meetup?.spotID }
        } catch {
            Logger.network.error("Loading the meetup failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    private static let meetupPollInterval: Duration = .seconds(3)

    /// The other person answers a proposal on their own device, so check back while it's pending.
    func watchPendingMeetup() async {
        while meetup?.status == .proposed {
            do {
                try await Task.sleep(for: Self.meetupPollInterval)
            } catch {
                return
            }
            await refreshMeetup()
        }
    }

    func respondToMeetup(confirm: Bool) async {
        guard let meetup else { return }
        do {
            self.meetup = try await safetyService.respondToMeetup(id: meetup.id, confirm: confirm)
        } catch {
            Logger.network.error("Answering the meetup failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    var isReadOnly: Bool {
        summary.chat.isReadOnly(now: now())
    }

    var canSend: Bool {
        !isReadOnly && !isSending && !trimmedDraft.isEmpty && trimmedDraft.count <= Message.maxLength
    }

    /// Messages with a day label wherever the day changes.
    var rows: [ChatRow] {
        var rows: [ChatRow] = []
        let calendar = Calendar.current
        for message in messages {
            if let previous = rows.last(where: \.isMessage)?.message, calendar.isDate(previous.createdAt, inSameDayAs: message.createdAt) {
                rows.append(.message(message))
            } else {
                rows.append(.day(calendar.startOfDay(for: message.createdAt)))
                rows.append(.message(message))
            }
        }
        return rows
    }

    func isMine(_ message: Message) -> Bool {
        message.senderID == viewerID
    }

    /// Runs for as long as the chat is on screen; `.task` cancels it when the view goes away.
    func listen() async {
        isDisconnected = false
        do {
            for try await message in chatService.messages(chatID: summary.chat.id) {
                insert(message)
            }
        } catch is CancellationError {
            return
        } catch {
            Logger.network.error("The chat stream stopped: \(error.localizedDescription, privacy: .private)")
            isDisconnected = true
        }
    }

    /// A failed send puts the text back so nothing typed is lost; sending again is the retry.
    func send() async {
        guard canSend else { return }
        let body = trimmedDraft
        draft = ""
        didFailToSend = false
        isSending = true
        defer { isSending = false }
        do {
            insert(try await chatService.send(body, chatID: summary.chat.id))
        } catch {
            Logger.network.error("Sending a message failed: \(error.localizedDescription, privacy: .private)")
            draft = body
            didFailToSend = true
        }
    }

    private var trimmedDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The stream and the send reply can both deliver the same message, so insert once, in time order.
    private func insert(_ message: Message) {
        guard !messages.contains(where: { $0.id == message.id }) else { return }
        let index = messages.firstIndex { $0.createdAt > message.createdAt } ?? messages.endIndex
        messages.insert(message, at: index)
    }
}

enum ChatRow: Identifiable, Hashable {
    case day(Date)
    case message(Message)

    var id: String {
        switch self {
        case .day(let date): "day-\(date.timeIntervalSince1970)"
        case .message(let message): message.id.uuidString
        }
    }

    var isMessage: Bool { message != nil }

    var message: Message? {
        guard case .message(let message) = self else { return nil }
        return message
    }
}

/// Resolves a chat route (by chat or by accepted offer) before showing the chat.
@MainActor
final class ChatLoaderViewModel: ObservableObject {
    enum State: Equatable {
        case loading, loaded(ChatSummary, campusTimeZone: TimeZone), failed
    }

    @Published private(set) var state: State = .loading

    private let route: ChatRoute
    private let chatService: ChatServiceProtocol
    private let campusService: CampusServiceProtocol

    init(route: ChatRoute, chatService: ChatServiceProtocol, campusService: CampusServiceProtocol) {
        self.route = route
        self.chatService = chatService
        self.campusService = campusService
    }

    func load() async {
        do {
            let summary = switch route {
            case .chat(let id): try await chatService.chat(id: id)
            case .offer(let offerID): try await chatService.chat(forOffer: offerID)
            }
            state = .loaded(summary, campusTimeZone: try await campusService.currentCampus().timeZone)
        } catch {
            Logger.network.error("Opening a chat failed: \(error.localizedDescription, privacy: .private)")
            state = .failed
        }
    }
}

enum ChatRoute: Hashable {
    case chat(UUID)
    case offer(UUID)
}
