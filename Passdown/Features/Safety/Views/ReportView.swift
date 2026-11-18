import SwiftUI

/// Report a person (and by default block them), then a confirmation.
struct ReportView: View {
    @StateObject private var viewModel: ReportViewModel
    private let onFinished: () -> Void
    @Environment(\.dismiss) private var dismiss

    init(viewModel: @autoclosure @escaping () -> ReportViewModel, onFinished: @escaping () -> Void = {}) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.onFinished = onFinished
    }

    var body: some View {
        NavigationStack {
            if let report = viewModel.sentReport {
                ResultScreen(
                    tone: .danger,
                    systemImage: "flag",
                    title: Text("Report received"),
                    message: report.alsoBlock
                        ? Text("\(viewModel.target.firstName) is blocked. Their messages and listings are hidden while the report is reviewed.")
                        : Text("Thanks. The report will be reviewed. \(viewModel.target.firstName) isn't blocked."),
                    accessory: { NoteCard(label: "Reason", note: String(localized: report.reason.title)) },
                    actions: {
                        Button {
                            onFinished()
                            dismiss()
                        } label: {
                            Text("Done")
                        }
                        .buttonStyle(.primary)
                    }
                )
            } else {
                ReportForm(viewModel: viewModel)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close", systemImage: "xmark") { dismiss() }
                        }
                    }
            }
        }
    }
}

private struct ReportForm: View {
    @ObservedObject var viewModel: ReportViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("What happened?")
                        .passdownTitleStyle()
                        .accessibilityAddTraits(.isHeader)
                    Text("Choose the closest reason. You'll review before sending.")
                        .font(.passdownSubheadline)
                        .foregroundStyle(Color.muted)
                }
                ForEach(ReportReason.allCases, id: \.self) { reason in
                    SelectableRow(title: Text(reason.title), isSelected: viewModel.reason == reason) {
                        viewModel.reason = reason
                    }
                }
                TextField(text: $viewModel.details, prompt: Text("Anything else we should know? (optional)"), axis: .vertical) {
                    Text("Details")
                }
                .lineLimit(2...5)
                .textFieldStyle(.passdown)
                NoticeCard(kind: .danger, title: "This also blocks the account", message: "They can't message you, and their listings are hidden from your feed.")
                if viewModel.didFail {
                    NoticeCard(kind: .warning, message: "Couldn't send the report. Check your connection and try again.")
                }
            }
            .padding(Spacing.md)
        }
        .background(Color.canvas)
        .navigationTitle(Text("Report and block"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Spacing.xs) {
                Button { Task { await viewModel.sendAndBlock() } } label: { Text("Send report and block") }
                    .buttonStyle(.primary(isLoading: viewModel.isSending))
                    .disabled(!viewModel.canSend)
                Button { Task { await viewModel.sendWithoutBlocking() } } label: { Text("Report without blocking") }
                    .buttonStyle(.secondary)
                    .disabled(!viewModel.canSend)
            }
            .padding(Spacing.md)
            .background(.bar)
        }
    }
}

extension ReportReason {
    var title: LocalizedStringResource {
        switch self {
        case .suspectedScam: "Suspected scam"
        case .paymentBeforeMeeting: "Asked for payment before meeting"
        case .harassment: "Harassment or threats"
        case .misleadingListing: "Misleading listing"
        case .somethingElse: "Something else"
        }
    }
}

/// A flag button that opens the report screen for one person. Used in toolbars across the app.
struct ReportButton: View {
    let target: UserSummary
    var listingID: UUID?
    var chatID: UUID?
    let services: AppServices
    var onFinished: () -> Void = {}
    @State private var isReporting = false

    var body: some View {
        Button { isReporting = true } label: {
            Label("Report \(target.firstName)", systemImage: "flag")
        }
        .fullScreenCover(isPresented: $isReporting) {
            ReportView(
                viewModel: ReportViewModel(target: target, listingID: listingID, chatID: chatID, safetyService: services.safety),
                onFinished: onFinished
            )
        }
    }
}

#Preview("Light") { ReportView(viewModel: ReportViewModel(target: UserSummary(DummySeed.Cast.marcus), safetyService: DummyBackend())) }
#Preview("Dark") { ReportView(viewModel: ReportViewModel(target: UserSummary(DummySeed.Cast.marcus), safetyService: DummyBackend())).preferredColorScheme(.dark) }
#Preview("XXXL") { ReportView(viewModel: ReportViewModel(target: UserSummary(DummySeed.Cast.marcus), safetyService: DummyBackend())).dynamicTypeSize(.accessibility5) }
