import SwiftUI

/// Community verification in three steps: phone, identity, verified, plus the pending and failed states.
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
        .navigationTitle(Text("Community verification"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            CommunityPrimaryAction(viewModel: viewModel, onFinished: onFinished)
                .padding(Spacing.md)
        }
    }
}

private struct CommunityProgress: View {
    let step: Int

    private let labels: [LocalizedStringResource] = ["Phone number", "Identity check", "Verified"]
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
        case .phone:
            StepHeader(title: "Confirm your phone", message: "We'll text a code to confirm this number belongs to you.")
            TextField("(555) 014-2186", text: $viewModel.phone)
                .textFieldStyle(.passdown)
                .textContentType(.telephoneNumber)
                .keyboardType(.phonePad)
                .accessibilityLabel(Text("Mobile number"))
        case .code:
            StepHeader(title: "Enter the code", message: "We texted a 6-digit code to your phone.")
            TextField("123456", text: $viewModel.code)
                .textFieldStyle(.passdown)
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .accessibilityLabel(Text("Verification code"))
        case .profile:
            StepHeader(title: "What should students call you?", message: "Students see your first name and last initial.")
            TextField("First name", text: $viewModel.firstName)
                .textFieldStyle(.passdown)
                .textContentType(.givenName)
                .accessibilityLabel(Text("First name"))
            TextField("Last initial", text: $viewModel.lastInitial)
                .textFieldStyle(.passdown)
                .accessibilityLabel(Text("Last initial"))
        case .identity:
            StepHeader(title: "Verify your identity", message: "A quick ID and selfie check keeps campus exchanges safe.")
            IdentityCard(systemImage: "checkmark.shield", title: "Identity check ready", message: "Have a government-issued ID available. Your details are not shown to students.")
        case .pending:
            StepHeader(title: "Verification pending", message: "Your identity check is still being reviewed. This usually takes a few minutes.")
            IdentityCard(systemImage: "clock", title: "We'll let you know", message: "You can browse once you're verified. Check back anytime.")
        case .failed:
            StepHeader(title: "Verification failed", message: "We couldn't confirm your identity. Make sure your ID is clear and matches your selfie, then try again.")
            IdentityCard(systemImage: "exclamationmark.shield", title: "Nothing was shared", message: "Students never see your ID or check results.")
        case .verified:
            VerifiedSummary(firstName: viewModel.profile?.firstName ?? "")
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

private struct IdentityCard: View {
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

/// The bottom button changes with the step; the identity step opens the stand-in check.
private struct CommunityPrimaryAction: View {
    @ObservedObject var viewModel: CommunityVerifyViewModel
    let onFinished: (Profile) -> Void
    @State private var isCheckingIdentity = false

    var body: some View {
        Group {
            switch viewModel.step {
            case .phone:
                button("Continue", enabled: viewModel.isPhoneValid) { await viewModel.sendCode() }
            case .code:
                button("Verify", enabled: viewModel.canVerify) { await viewModel.verifyCode() }
            case .profile:
                button("Continue", enabled: viewModel.canSaveProfile) { await viewModel.saveProfile() }
            case .identity:
                Button { isCheckingIdentity = true } label: { Text("Start identity check") }
                    .buttonStyle(.primary)
            case .pending:
                button("Check status", enabled: true) { await viewModel.checkStatus() }
            case .failed:
                Button { viewModel.retryIdentityCheck() } label: { Text("Try again") }
                    .buttonStyle(.primary)
            case .verified:
                Button {
                    if let profile = viewModel.profile { onFinished(profile) }
                } label: {
                    Text("Explore community listings")
                }
                .buttonStyle(.primary)
            }
        }
        .sheet(isPresented: $isCheckingIdentity) {
            IdentityCheckStandIn { result in
                isCheckingIdentity = false
                Task { await viewModel.completeIdentityCheck(result) }
            }
        }
    }

    private func button(_ title: LocalizedStringResource, enabled: Bool, action: @escaping () async -> Void) -> some View {
        Button { Task { await action() } } label: { Text(title) }
            .buttonStyle(.primary(isLoading: viewModel.isLoading))
            .disabled(!enabled)
    }
}

/// Stands in for the identity provider's own sheet until the real SDK is wired up. Nothing is checked:
/// it lets you pick the outcome so every state can be tried.
private struct IdentityCheckStandIn: View {
    let onResult: (IdentityCheckResult) -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Spacing.md) {
                NoticeCard(kind: .warning, title: "Test identity check", message: "This stands in for the real ID and selfie check. No document is read and nothing is sent.")
                Button { onResult(.approved) } label: { Text("Approve") }.buttonStyle(.primary)
                Button { onResult(.pending) } label: { Text("Leave pending") }.buttonStyle(.secondary)
                Button { onResult(.declined) } label: { Text("Decline") }.buttonStyle(.secondary)
                Spacer()
            }
            .padding(Spacing.md)
            .navigationTitle(Text("Identity check"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }
}

@MainActor
private func previewVerify(resuming profile: Profile? = nil) -> some View {
    NavigationStack {
        CommunityVerifyView(viewModel: CommunityVerifyViewModel(communityService: DummyBackend(), resuming: profile), onFinished: { _ in })
    }
}

#Preview("Phone, Light") { previewVerify() }
#Preview("Verified, Dark") { previewVerify(resuming: DummySeed.Cast.linda).preferredColorScheme(.dark) }
#Preview("Pending, XXXL") {
    let linda = DummySeed.Cast.linda
    previewVerify(resuming: Profile(id: linda.id, campusID: linda.campusID, role: .community, firstName: "Linda", lastInitial: "R", classYear: nil, verification: .pending))
        .dynamicTypeSize(.accessibility5)
}
