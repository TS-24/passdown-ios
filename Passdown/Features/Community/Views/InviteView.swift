import SwiftUI

/// "Invite a neighbor": a student's two invites a month, and who has joined with them.
struct InviteView: View {
    @StateObject private var viewModel: InviteViewModel

    init(viewModel: @autoclosure @escaping () -> InviteViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel())
    }

    var body: some View {
        content
            .background(Color.canvas)
            .navigationTitle(Text("Invite a neighbor"))
            .navigationBarTitleDisplayMode(.inline)
            .alert(
                "Couldn't update your invites",
                isPresented: Binding(get: { viewModel.failure != nil }, set: { if !$0 { viewModel.failure = nil } }),
                presenting: viewModel.failure
            ) { _ in
                Button("OK", role: .cancel) {}
            } message: { failure in
                Text(verbatim: failure.localizedDescription)
            }
            .task { await viewModel.load() }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.loadState {
        case .loading:
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            StateView(kind: .error, title: "Couldn't load your invites", message: "Check your connection and try again.", actionTitle: "Retry") {
                Task { await viewModel.load() }
            }
        case .loaded:
            InviteContent(viewModel: viewModel)
        }
    }
}

private struct InviteContent: View {
    @ObservedObject var viewModel: InviteViewModel

    var body: some View {
        List {
            Section {
                Text("Know someone off campus, like a landlord or a family nearby? They'll see listings students share with the community and can offer cash.")
                    .font(.passdownBody)
                Text("\(viewModel.remainingThisMonth) of \(Invite.monthlyLimit) invites left this month")
                    .font(.passdownHeadline)
                Button { Task { await viewModel.createInvite() } } label: { Text("Create invite link") }
                    .buttonStyle(.primary(isLoading: viewModel.isCreating))
                    .disabled(!viewModel.canCreate)
                if let invite = viewModel.newInvite {
                    NewInviteCard(invite: invite)
                }
            } footer: {
                Text("Links work for 14 days. A Passdown moderator approves everyone who joins.")
            }
            if !viewModel.invites.isEmpty {
                Section("Your invites") {
                    ForEach(viewModel.invites) { invite in
                        InviteRow(invite: invite)
                            .swipeActions {
                                if invite.status == .waiting {
                                    Button("Revoke", role: .destructive) { Task { await viewModel.revoke(invite) } }
                                }
                            }
                    }
                }
            }
        }
        .refreshable { await viewModel.load() }
    }
}

private struct NewInviteCard: View {
    let invite: Invite

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text("Invite code")
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
            Text(verbatim: invite.code)
                .font(.passdownTitle2.monospaced())
                .textSelection(.enabled)
                .accessibilityLabel(Text("Invite code \(invite.code.map(String.init).joined(separator: " "))"))
            ShareLink(item: invite.shareURL, message: Text("Join me on Passdown, where students pass things down before they move out. Open this link, or enter code \(invite.code) in the app.")) {
                Label("Share invite link", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.secondary)
        }
        .padding(.vertical, Spacing.xs)
    }
}

private struct InviteRow: View {
    let invite: Invite

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(verbatim: invite.code)
                .font(.passdownHeadline.monospaced())
            status
                .font(.passdownSubheadline)
                .foregroundStyle(Color.muted)
        }
        .accessibilityElement(children: .combine)
    }

    private var status: Text {
        switch invite.status {
        case .waiting: Text("Not used yet. Works until \(invite.expiresAt.formatted(date: .abbreviated, time: .omitted)).")
        case .expired: Text("Expired")
        case .joined(let name): Text("\(name) joined and is waiting for approval")
        case .approved(let name): Text("\(name) joined")
        case .declined(let name): Text("\(name) wasn't approved")
        }
    }
}

#Preview("Light") {
    NavigationStack { InviteView(viewModel: InviteViewModel(communityService: DummyBackend())) }
}

#Preview("XXXL, Dark") {
    NavigationStack { InviteView(viewModel: InviteViewModel(communityService: DummyBackend())) }
        .dynamicTypeSize(.accessibility5)
        .preferredColorScheme(.dark)
}
