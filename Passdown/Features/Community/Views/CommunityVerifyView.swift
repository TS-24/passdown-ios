import SwiftUI

/// Joining as a community member in three steps: invite, account, approval.
struct CommunityVerifyView: View {
    @StateObject private var viewModel: CommunityVerifyViewModel
    private let onFinished: (Profile) -> Void

    init(viewModel: @autoclosure @escaping () -> CommunityVerifyViewModel, onFinished: @escaping (Profile) -> Void) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.onFinished = onFinished
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                CommunityProgress(step: viewModel.progressStep)
                CommunityStepContent(viewModel: viewModel)
                if let error = viewModel.error {
                    NoticeCard(kind: .danger, message: "\(error.localizedDescription)")
                }
            }
            .padding(Spacing.md)
        }
        .background(Color.canvas)
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(Text("Join as a community member"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            CommunityPrimaryAction(viewModel: viewModel, onFinished: onFinished)
                .padding(Spacing.md)
        }
        .task { await viewModel.lookUpLinkedInvite() }
    }
}

private struct CommunityProgress: View {
    let step: Int

    private let labels: [LocalizedStringResource] = ["Invite", "Account", "Approval"]
    @ScaledMetric(relativeTo: .footnote) private var circleSize: CGFloat = 28

    var body: some View {
        HStack(alignment: .top) {
            ForEach(Array(labels.enumerated()), id: \.offset) { index, label in
                let number = index + 1
                VStack(spacing: Spacing.xxs) {
                    ZStack {
                        Circle().fill(number <= step ? Color.brand : Color.neutralSoft)
                        if number < step {
                            Image(systemName: "checkmark").font(.passdownBadge)
                        } else {
                            Text(number, format: .number).font(.passdownBadge)
                        }
                    }
                    .foregroundStyle(number <= step ? Color.onBrand : Color.muted)
                    .frame(width: circleSize, height: circleSize)
                    Text(label)
                        .font(.passdownFootnote)
                        .foregroundStyle(number <= step ? Color.brand : Color.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Step \(step) of \(labels.count)"))
    }
}

private struct CommunityStepContent: View {
    @ObservedObject var viewModel: CommunityVerifyViewModel

    var body: some View {
        switch viewModel.step {
        case .invite:
            StepHeader(title: "Enter your invite code", message: "A student sends you a link or a 10-character code. Everyone joins through a student they know.")
            TextField("ABCDE23456", text: $viewModel.inviteCode)
                .textFieldStyle(.passdown)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .accessibilityLabel(Text("Invite code"))
            Button("Already joined? Sign in") { viewModel.chooseSignIn() }
                .font(.passdownSubheadlineEmphasized)
                .frame(minHeight: Size.minTapTarget)
        case .account:
            if let invite = viewModel.invite {
                StatusCard(systemImage: "envelope.open", title: "\(invite.inviterName) invited you", message: "Join Passdown near \(invite.campusName).")
            }
            StepHeader(title: "Create your account", message: "Use your own email. We'll send a link to confirm it.")
            AccountFields(viewModel: viewModel)
        case .signIn:
            StepHeader(title: "Sign in", message: "Use the email and password you joined with.")
            AccountFields(viewModel: viewModel)
        case .checkInbox:
            StepHeader(title: "Check your inbox", message: "We sent a link to \(viewModel.email.normalizedEmail). Tap it, then come back here.")
            Button("Resend email") { Task { await viewModel.resendVerificationEmail() } }
                .buttonStyle(.secondary)
                .disabled(viewModel.isLoading)
        case .profile:
            StepHeader(title: "What should students call you?", message: "Students see your first name and last initial.")
            TextField("First name", text: $viewModel.firstName)
                .textFieldStyle(.passdown)
                .textContentType(.givenName)
                .accessibilityLabel(Text("First name"))
            TextField("Last initial", text: $viewModel.lastInitial)
                .textFieldStyle(.passdown)
                .accessibilityLabel(Text("Last initial"))
        case .pending:
            StepHeader(title: "Waiting for approval", message: "A Passdown moderator checks everyone who joins, usually within a day. You can browse once you're approved.")
            StatusCard(systemImage: "clock", title: "Your account is in", message: "Check back anytime.")
        case .failed:
            StepHeader(title: "Not approved", message: "A moderator couldn't approve this account. If that seems wrong, ask the student who invited you.")
            StatusCard(systemImage: "exclamationmark.shield", title: "Nothing was shared", message: "Students never saw your account.")
        case .verified:
            VerifiedSummary(firstName: viewModel.profile?.firstName ?? "")
        }
    }
}

/// Next on the email moves to the password and Go submits, as on the student screen, since the
/// password can sit under the button bar while the keyboard is up.
private struct AccountFields: View {
    @ObservedObject var viewModel: CommunityVerifyViewModel
    @FocusState private var focusedField: Field?

    private enum Field {
        case email, password
    }

    var body: some View {
        TextField("you@example.com", text: $viewModel.email)
            .textFieldStyle(.passdown)
            .textContentType(.emailAddress)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.next)
            .focused($focusedField, equals: .email)
            .onSubmit { focusedField = .password }
            .accessibilityLabel(Text("Email"))
        VStack(alignment: .leading, spacing: Spacing.xs) {
            SecureField("Password", text: $viewModel.password)
                .textFieldStyle(.passdown)
                .textContentType(.password)
                .submitLabel(.go)
                .focused($focusedField, equals: .password)
                .onSubmit { Task { await viewModel.submitAccount() } }
                .accessibilityLabel(Text("Password"))
            Text("At least \(OnboardingViewModel.minPasswordLength) characters.")
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
        }
    }
}

private struct StepHeader: View {
    let title: LocalizedStringResource
    let message: LocalizedStringResource

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(title)
                .passdownTitleStyle()
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.passdownBody)
                .foregroundStyle(Color.muted)
        }
    }
}

private struct StatusCard: View {
    let systemImage: String
    let title: LocalizedStringResource
    let message: LocalizedStringResource

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Image(systemName: systemImage)
                .font(.passdownDisplay)
                .accessibilityHidden(true)
            Text(title).font(.passdownHeadline)
            Text(message).font(.passdownSubheadline).multilineTextAlignment(.center)
        }
        .foregroundStyle(Color.trust)
        .frame(maxWidth: .infinity)
        .padding(Spacing.lg)
        .background(Color.trustSoft, in: RoundedRectangle(cornerRadius: Radius.md))
        .accessibilityElement(children: .combine)
    }
}

private struct VerifiedSummary: View {
    let firstName: String

    var body: some View {
        VStack(spacing: Spacing.md) {
            Image(systemName: "checkmark")
                .font(.passdownDisplay)
                .foregroundStyle(Color.brand)
                .frame(width: Size.avatarLarge, height: Size.avatarLarge)
                .background(Color.brandSoft, in: Circle())
                .accessibilityHidden(true)
            Text("You're verified")
                .passdownTitleStyle()
                .accessibilityAddTraits(.isHeader)
            Text("\(firstName), you can browse student listings shared with the community and make cash offers.")
                .font(.passdownBody)
                .foregroundStyle(Color.muted)
                .multilineTextAlignment(.center)
            VerificationBadge(level: .community)
        }
        .frame(maxWidth: .infinity)
    }
}

/// The bottom button changes with the step.
private struct CommunityPrimaryAction: View {
    @ObservedObject var viewModel: CommunityVerifyViewModel
    let onFinished: (Profile) -> Void

    var body: some View {
        switch viewModel.step {
        case .invite:
            button("Continue", enabled: viewModel.canLookUpInvite) { await viewModel.lookUpInvite() }
        case .account:
            button("Create account", enabled: viewModel.canSubmitAccount) { await viewModel.createAccount() }
        case .signIn:
            button("Sign in", enabled: viewModel.canSubmitAccount) { await viewModel.signIn() }
        case .checkInbox:
            button("I've confirmed my email", enabled: true) { await viewModel.checkVerification() }
        case .profile:
            button("Continue", enabled: viewModel.canSaveProfile) { await viewModel.saveProfile() }
        case .pending:
            button("Check status", enabled: true) { await viewModel.checkStatus() }
        case .failed:
            EmptyView()
        case .verified:
            Button {
                if let profile = viewModel.profile { onFinished(profile) }
            } label: {
                Text("Explore community listings")
            }
            .buttonStyle(.primary)
        }
    }

    private func button(_ title: LocalizedStringResource, enabled: Bool, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: { Text(title) }
            .buttonStyle(.primary(isLoading: viewModel.isLoading))
            .disabled(!enabled)
    }
}

@MainActor
private func previewVerify(inviteCode: String = "", resuming profile: Profile? = nil) -> some View {
    let backend = DummyBackend()
    return NavigationStack {
        CommunityVerifyView(
            viewModel: CommunityVerifyViewModel(communityService: backend, authService: backend, inviteCode: inviteCode, resuming: profile),
            onFinished: { _ in }
        )
    }
}

#Preview("Invite, Light") { previewVerify() }
#Preview("From a link, Dark") { previewVerify(inviteCode: DummySeed.Invites.open).preferredColorScheme(.dark) }
#Preview("Verified") { previewVerify(resuming: DummySeed.Cast.linda) }
#Preview("Pending, XXXL") {
    let linda = DummySeed.Cast.linda
    previewVerify(resuming: Profile(id: linda.id, campusID: linda.campusID, role: .community, firstName: "Linda", lastInitial: "R", classYear: nil, verification: .pending))
        .dynamicTypeSize(.accessibility5)
}
