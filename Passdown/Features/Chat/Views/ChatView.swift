import SwiftUI

/// A chat route resolved to its chat, then shown.
struct ChatLoaderView: View {
    @StateObject private var viewModel: ChatLoaderViewModel
    private let viewerID: UUID
    private let services: AppServices

    init(route: ChatRoute, viewerID: UUID, services: AppServices) {
        _viewModel = StateObject(wrappedValue: ChatLoaderViewModel(route: route, chatService: services.chats, campusService: services.campus))
        self.viewerID = viewerID
        self.services = services
    }

    var body: some View {
        switch viewModel.state {
        case .loading:
            ProgressView().task { await viewModel.load() }
        case .failed:
            StateView(kind: .error, title: "Couldn't open this chat", message: "Check your connection and try again.", actionTitle: "Retry") {
                Task { await viewModel.load() }
            }
        case .loaded(let summary, let campusTimeZone):
            ChatView(
                viewModel: ChatViewModel(summary: summary, viewerID: viewerID, chatService: services.chats, safetyService: services.safety),
                campusTimeZone: campusTimeZone,
                services: services
            )
        }
    }
}

/// Messages between the two people in an accepted exchange.
struct ChatView: View {
    @StateObject private var viewModel: ChatViewModel
    private let campusTimeZone: TimeZone
    private let services: AppServices
    @Environment(\.dismiss) private var dismiss
    @State private var isPlanningMeetup = false
    @State private var isReporting = false

    init(viewModel: @autoclosure @escaping () -> ChatViewModel, campusTimeZone: TimeZone, services: AppServices) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.campusTimeZone = campusTimeZone
        self.services = services
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: Spacing.xs) {
                ForEach(viewModel.rows) { row in
                    switch row {
                    case .day(let day): DayLabel(day: day)
                    case .message(let message): MessageBubble(message: message, isMine: viewModel.isMine(message))
                    }
                }
                if !viewModel.isReadOnly {
                    MeetupCard(viewModel: viewModel, campusTimeZone: campusTimeZone) { isPlanningMeetup = true }
                        .padding(.top, Spacing.sm)
                }
            }
            .padding(Spacing.md)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            ChatContextHeader(summary: viewModel.summary)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ChatComposer(viewModel: viewModel, onPlanMeetup: { isPlanningMeetup = true }, onReport: { isReporting = true })
        }
        .navigationTitle(Text(verbatim: viewModel.summary.otherPerson.displayName))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { isReporting = true } label: { Label("Report \(viewModel.summary.otherPerson.firstName)", systemImage: "flag") }
            }
        }
        .fullScreenCover(isPresented: $isPlanningMeetup, onDismiss: { Task { await viewModel.refreshMeetup() } }) {
            MeetupPlannerView(viewModel: MeetupPlannerViewModel(chat: viewModel.summary, campusTimeZone: campusTimeZone, safetyService: services.safety))
        }
        .fullScreenCover(isPresented: $isReporting) {
            ReportView(
                viewModel: ReportViewModel(target: viewModel.summary.otherPerson, chatID: viewModel.summary.chat.id, safetyService: services.safety),
                onFinished: { dismiss() }
            )
        }
        .task { await viewModel.listen() }
        .task { await viewModel.refreshMeetup() }
        .task(id: viewModel.meetup?.status) { await viewModel.watchPendingMeetup() }
    }
}

private struct ChatContextHeader: View {
    let summary: ChatSummary

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.xs) { content }
            VStack(spacing: Spacing.xxs) { content }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xs)
        .padding(.horizontal, Spacing.md)
        .background(Color.trustSoft)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var content: some View {
        VerificationBadge(level: summary.otherPerson.verification)
        Text(verbatim: summary.offer.chatContextText)
            .font(.passdownFootnote)
            .foregroundStyle(Color.muted)
    }
}

private struct DayLabel: View {
    let day: Date

    var body: some View {
        label
            .font(.passdownFootnote)
            .foregroundStyle(Color.muted)
            .padding(.vertical, Spacing.xs)
            .accessibilityAddTraits(.isHeader)
    }

    private var label: Text {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return Text("Today") }
        if calendar.isDateInYesterday(day) { return Text("Yesterday") }
        return Text(day, format: .dateTime.month(.abbreviated).day())
    }
}

private struct MessageBubble: View {
    let message: Message
    let isMine: Bool

    var body: some View {
        HStack {
            if isMine { Spacer(minLength: Spacing.xxl) }
            Text(verbatim: message.body)
                .font(.passdownBody)
                .foregroundStyle(isMine ? Color.onBrand : Color.ink)
                .padding(.horizontal, Spacing.sm)
                .padding(.vertical, Spacing.xs)
                .background(isMine ? Color.brand : Color.surface, in: bubbleShape)
                .overlay { if !isMine { bubbleShape.stroke(Color.line, lineWidth: Size.hairline) } }
                .accessibilityLabel(isMine ? Text("You: \(message.body)") : Text(verbatim: message.body))
            if !isMine { Spacer(minLength: Spacing.xxl) }
        }
    }

    /// The tail corner is tighter, as in Figma.
    private var bubbleShape: UnevenRoundedRectangle {
        UnevenRoundedRectangle(
            topLeadingRadius: Radius.md,
            bottomLeadingRadius: isMine ? Radius.md : Spacing.xxs,
            bottomTrailingRadius: isMine ? Spacing.xxs : Radius.md,
            topTrailingRadius: Radius.md
        )
    }
}

/// "Plan a public meetup", or the meetup's place, time, and status once proposed.
private struct MeetupCard: View {
    @ObservedObject var viewModel: ChatViewModel
    let campusTimeZone: TimeZone
    let onPlan: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Button(action: onPlan) {
                HStack(spacing: Spacing.sm) {
                    Image(systemName: viewModel.meetup?.status == .confirmed ? "checkmark.seal" : "map")
                        .font(.passdownTitle2)
                        .foregroundStyle(Color.brand)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(title).font(.passdownHeadline).foregroundStyle(Color.ink)
                        Text(verbatim: subtitle).font(.passdownFootnote).foregroundStyle(Color.muted)
                    }
                    Spacer(minLength: Spacing.xs)
                    Image(systemName: "chevron.right")
                        .foregroundStyle(Color.muted)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            if viewModel.canRespondToMeetup {
                HStack(spacing: Spacing.xs) {
                    Button { Task { await viewModel.respondToMeetup(confirm: false) } } label: { Text("Suggest another") }
                        .buttonStyle(.secondary)
                    Button { Task { await viewModel.respondToMeetup(confirm: true) } } label: { Text("Confirm") }
                        .buttonStyle(.primary)
                }
            }
        }
        .padding(Spacing.md)
        .background(Color.brandSoft, in: RoundedRectangle(cornerRadius: Radius.md))
        .accessibilityElement(children: .contain)
    }

    private var title: LocalizedStringResource {
        let name = viewModel.summary.otherPerson.firstName
        switch viewModel.meetup?.status {
        case nil, .declined: return "Plan a public meetup"
        case .proposed where viewModel.meetup?.proposedBy == viewModel.viewerID: return "Meetup proposed, waiting for \(name)"
        case .proposed: return "\(name) proposed a meetup"
        case .confirmed: return "\(name) confirmed the meetup"
        }
    }

    private var subtitle: String {
        guard let meetup = viewModel.meetup, meetup.status != .declined, let spot = viewModel.meetupSpot else {
            return String(localized: "Choose a place and time together")
        }
        let formatter = DeadlineFormatter(timeZone: campusTimeZone)
        return "\(spot.name) · \(formatter.dayText(meetup.proposedAt)) \(formatter.timeText(meetup.proposedAt))"
    }
}

private struct ChatComposer: View {
    @ObservedObject var viewModel: ChatViewModel
    let onPlanMeetup: () -> Void
    let onReport: () -> Void

    var body: some View {
        Group {
            if viewModel.isReadOnly {
                Text("This chat closed a week after the exchange. You can still read it.")
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
                    .frame(maxWidth: .infinity)
            } else {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    if viewModel.didFailToSend {
                        Text("Not sent. Tap send to try again.")
                            .font(.passdownFootnote)
                            .foregroundStyle(Color.danger)
                    }
                    inputRow
                }
            }
        }
        .padding(Spacing.sm)
        .background(.bar)
    }

    private var inputRow: some View {
        HStack(alignment: .bottom, spacing: Spacing.xs) {
            Menu {
                Button("Plan a meetup", systemImage: "map", action: onPlanMeetup)
                Button("Report", systemImage: "flag", action: onReport)
            } label: {
                Image(systemName: "plus")
                    .font(.passdownHeadline)
                    .frame(width: Size.minTapTarget, height: Size.minTapTarget)
            }
            .accessibilityLabel(Text("More actions"))
            TextField(text: $viewModel.draft, prompt: Text("Message \(viewModel.summary.otherPerson.firstName)"), axis: .vertical) {
                Text("Message")
            }
            .lineLimit(1...5)
            .textFieldStyle(.passdown)
            .accessibilityLabel(Text("Message \(viewModel.summary.otherPerson.firstName)"))
            Button {
                Task { await viewModel.send() }
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.passdownTitle)
                    .foregroundStyle(viewModel.canSend ? Color.brand : Color.muted)
                    .frame(width: Size.minTapTarget, height: Size.minTapTarget)
            }
            .disabled(!viewModel.canSend)
            .accessibilityLabel(Text("Send"))
        }
    }
}

@MainActor
private func previewChat(_ chatID: UUID) -> some View {
    NavigationStack {
        ChatLoaderView(route: .chat(chatID), viewerID: PreviewData.jordan.id, services: AppServices.dummy())
    }
}

#Preview("Light") { previewChat(DummySeed.Chats.deskChatID) }
#Preview("Dark") { previewChat(DummySeed.Chats.fanChatID).preferredColorScheme(.dark) }
#Preview("Read-only, XXXL") { previewChat(DummySeed.Chats.textbookChatID).dynamicTypeSize(.accessibility5) }
