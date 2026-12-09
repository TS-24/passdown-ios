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
        case .loaded(let summary, let campusTimeZone, let pickupSpotName):
            ChatView(
                viewModel: ChatViewModel(summary: summary, viewerID: viewerID, pickupSpotName: pickupSpotName, chatService: services.chats),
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
    @State private var isReporting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                if !viewModel.isReadOnly && !viewModel.isPickupReminderHidden {
                    PickupReminderCard(viewModel: viewModel, campusTimeZone: campusTimeZone) {
                        withAnimation(reminderAnimation) { viewModel.hidePickupReminder() }
                    }
                    .padding(.top, Spacing.sm)
                    .transition(reminderTransition)
                }
            }
            .padding(Spacing.md)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.canvas)
        .safeAreaInset(edge: .top, spacing: 0) {
            ChatContextHeader(summary: viewModel.summary, contextText: viewModel.contextText)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ChatComposer(viewModel: viewModel, onReport: { isReporting = true })
        }
        .navigationTitle(Text(verbatim: viewModel.summary.otherPerson.displayName))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { isReporting = true } label: { Label("Report \(viewModel.summary.otherPerson.firstName)", systemImage: "flag") }
            }
        }
        .fullScreenCover(isPresented: $isReporting) {
            ReportView(
                viewModel: ReportViewModel(target: viewModel.summary.otherPerson, chatID: viewModel.summary.chat.id, safetyService: services.safety),
                onFinished: { dismiss() }
            )
        }
        .task { await viewModel.listen() }
    }

    private static let reminderAnimationSeconds: Double = 0.3

    /// Eases out without bouncing; Reduce Motion gets a plain fade over the same time.
    private var reminderAnimation: Animation {
        reduceMotion ? .easeInOut(duration: Self.reminderAnimationSeconds) : .smooth(duration: Self.reminderAnimationSeconds)
    }

    /// Shrinks slightly as it fades; a plain fade when Reduce Motion is on.
    private var reminderTransition: AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.95).combined(with: .opacity)
    }
}

private struct ChatContextHeader: View {
    let summary: ChatSummary
    let contextText: String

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
        Text(verbatim: contextText)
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

/// Reminds both people where and when the seller said to pick up, as listed. Changing the time is a conversation,
/// and either person can hide it once they've seen it.
private struct PickupReminderCard: View {
    @ObservedObject var viewModel: ChatViewModel
    let campusTimeZone: TimeZone
    let onHide: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            Image(systemName: "mappin.and.ellipse")
                .font(.passdownTitle2)
                .foregroundStyle(Color.brand)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title).font(.passdownHeadline).foregroundStyle(Color.ink)
                Text(verbatim: viewModel.pickupTimeText(in: campusTimeZone))
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.ink)
                Text("Need a different time? Agree on one here.")
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            hideButton
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.brandSoft, in: RoundedRectangle(cornerRadius: Radius.md))
        .accessibilityElement(children: .contain)
    }

    /// Tucked into the corner, with a full-size tap target.
    private var hideButton: some View {
        Button(action: onHide) {
            Image(systemName: "xmark")
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
                .frame(width: Size.minTapTarget, height: Size.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding([.top, .trailing], -Spacing.sm)
        .accessibilityLabel(Text("Hide pickup reminder"))
    }

    private var title: LocalizedStringResource {
        guard let spot = viewModel.pickupSpotName else { return "Pickup spot from the listing" }
        return "Pickup at \(spot)"
    }
}

private struct ChatComposer: View {
    @ObservedObject var viewModel: ChatViewModel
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
