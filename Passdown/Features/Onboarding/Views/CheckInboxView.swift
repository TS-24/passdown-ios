import SwiftUI

/// Waits for the student to tap the verification link Firebase emailed them.
struct CheckInboxView: View {
    @ObservedObject var viewModel: OnboardingViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Check your inbox")
                        .passdownTitleStyle()
                        .accessibilityAddTraits(.isHeader)
                    Text("We sent a link to \(viewModel.normalizedEmail). Tap it to confirm it's you, then come back here.")
                        .font(.passdownBody)
                        .foregroundStyle(Color.muted)
                }
                if let error = viewModel.error {
                    NoticeCard(kind: error == .notVerifiedYet ? .warning : .danger, message: "\(error.localizedDescription)")
                }
                NoticeCard(kind: .info, message: "Can't find it? Check your spam or junk folder.")
                ResendEmailButton(viewModel: viewModel)
            }
            .padding(Spacing.md)
        }
        .safeAreaInset(edge: .bottom) {
            Button("I've confirmed my email") { Task { await viewModel.checkVerification() } }
                .buttonStyle(.primary(isLoading: viewModel.isLoading))
                .padding(Spacing.md)
        }
        .background(Color.canvas)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ResendEmailButton: View {
    @ObservedObject var viewModel: OnboardingViewModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let secondsLeft = viewModel.secondsUntilResend(at: context.date)
            Button {
                Task { await viewModel.resendVerificationEmail() }
            } label: {
                if secondsLeft > 0 {
                    Text("Resend email in \(secondsLeft)s")
                } else {
                    Text("Resend email")
                }
            }
            .font(.passdownSubheadlineEmphasized)
            .foregroundStyle(secondsLeft > 0 ? Color.muted : Color.brand)
            .frame(minHeight: Size.minTapTarget)
            .disabled(secondsLeft > 0)
        }
    }
}

@MainActor
private func previewViewModel(checkResult: SignInResult = .signedIn(nil)) -> OnboardingViewModel {
    let authService = MockAuthService(checkResult: .success(checkResult))
    let viewModel = OnboardingViewModel(authService: authService, profileService: MockProfileService())
    viewModel.email = "ava@northlake.edu"
    viewModel.password = "correct horse"
    return viewModel
}

#Preview("Light") {
    let viewModel = previewViewModel()
    NavigationStack { CheckInboxView(viewModel: viewModel) }
        .task { await viewModel.signIn() }
}

#Preview("Not confirmed yet, Dark") {
    let viewModel = previewViewModel(checkResult: .needsEmailVerification)
    NavigationStack { CheckInboxView(viewModel: viewModel) }
        .task {
            await viewModel.signIn()
            await viewModel.checkVerification()
        }
        .preferredColorScheme(.dark)
}

#Preview("XXXL") {
    let viewModel = previewViewModel()
    NavigationStack { CheckInboxView(viewModel: viewModel) }
        .task { await viewModel.signIn() }
        .dynamicTypeSize(.accessibility5)
}
