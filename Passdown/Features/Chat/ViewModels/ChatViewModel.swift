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
    @Published private(set) var isPickupReminderHidden: Bool

    let summary: ChatSummary
    let viewerID: UUID
    /// The pickup spot the seller chose when posting, or nil if the campus no longer lists it.
    let pickupSpotName: String?
    private let chatService: ChatServiceProtocol
    private let settings: UserDefaults
    private let now: () -> Date

    /// Chats whose pickup reminder this person hid, so it stays hidden on this device.
    private static let hiddenPickupRemindersKey = "hiddenPickupReminderChatIDs"

    init(
        summary: ChatSummary, viewerID: UUID, pickupSpotName: String? = nil, chatService: ChatServiceProtocol,
        settings: UserDefaults = .standard, now: @escaping () -> Date = Date.init
    ) {
        self.summary = summary
        self.viewerID = viewerID
        self.pickupSpotName = pickupSpotName
        self.chatService = chatService
        self.settings = settings
        self.now = now
        isPickupReminderHidden = Self.hiddenPickupReminderIDs(in: settings).contains(summary.chat.id.uuidString)
    }

    /// The header line: what's being exchanged, then where to pick it up.
    var contextText: String {
        guard let pickupSpotName else { return summary.offer.chatContextText }
        return "\(summary.offer.chatContextText) · \(pickupSpotName)"
    }

    /// Each person hides it for themselves; the other person still sees theirs.
    func hidePickupReminder() {
        var hiddenIDs = Self.hiddenPickupReminderIDs(in: settings)
        hiddenIDs.insert(summary.chat.id.uuidString)
        settings.set(hiddenIDs.sorted(), forKey: Self.hiddenPickupRemindersKey)
        isPickupReminderHidden = true
    }

    private static func hiddenPickupReminderIDs(in settings: UserDefaults) -> Set<String> {
        Set(settings.stringArray(forKey: hiddenPickupRemindersKey) ?? [])
    }

    /// The pickup time the seller listed; the chat is where the two agree on a different one.
    var pickupDeadline: Date {
        summary.offer.listing.listing.availableUntil
    }

    /// "Pick up by Dec 11 at 8:03 PM", in the campus time zone so both people see the same time.
    func pickupTimeText(in campusTimeZone: TimeZone) -> String {
        DeadlineFormatter(timeZone: campusTimeZone).pickupBy(pickupDeadline, now: now())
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
        case loading, loaded(ChatSummary, campusTimeZone: TimeZone, pickupSpotName: String?), failed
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
            let campus = try await campusService.currentCampus()
            let pickupSpotName = campus.area(withID: summary.offer.listing.listing.pickupAreaID)?.name
            state = .loaded(summary, campusTimeZone: campus.timeZone, pickupSpotName: pickupSpotName)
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
