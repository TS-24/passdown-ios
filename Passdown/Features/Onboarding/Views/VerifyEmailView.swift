import SwiftUI

struct VerifyEmailView: View {
    @ObservedObject var viewModel: OnboardingViewModel

    private enum Field {
        case email, password
    }

    @FocusState private var focusedField: Field?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Sign in with your school email")
                        .passdownTitleStyle()
                        .accessibilityAddTraits(.isHeader)
                    Text("New here? We'll create your account and email you a link to confirm it. Only verified students can see listings.")
                        .font(.passdownBody)
                        .foregroundStyle(Color.muted)
                }
                TextField("you@school.edu", text: $viewModel.email)
                    .textFieldStyle(.passdown)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.next)
                    .focused($focusedField, equals: .email)
                    .onSubmit { focusedField = .password }
                    .accessibilityLabel(Text("School email"))
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    SecureField("Password", text: $viewModel.password)
                        .textFieldStyle(.passdown)
                        .textContentType(.password)
                        .submitLabel(.go)
                        .focused($focusedField, equals: .password)
                        .onSubmit { Task { await viewModel.signIn() } }
                        .accessibilityLabel(Text("Password"))
                    Text("At least \(OnboardingViewModel.minPasswordLength) characters.")
                        .font(.passdownFootnote)
                        .foregroundStyle(Color.muted)
                }
                Button("Forgot password?") { Task { await viewModel.sendPasswordReset() } }
                    .font(.passdownSubheadlineEmphasized)
                    .frame(minHeight: Size.minTapTarget)
                    .disabled(!viewModel.canSendPasswordReset)
                    .accessibilityHint(Text("Emails a link to reset the password for the email above"))
                if let error = viewModel.error {
                    NoticeCard(kind: .danger, message: "\(error.localizedDescription)")
                }
                if let resetEmail = viewModel.passwordResetEmail {
                    NoticeCard(kind: .info, message: "If \(resetEmail) has an account, we sent it a link to reset the password. Use the new password here.")
                }
                NoticeCard(kind: .info, message: "Your email is never shown to other students.")
            }
            .padding(Spacing.md)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Continue") { Task { await viewModel.signIn() } }
                .buttonStyle(.primary(isLoading: viewModel.isLoading))
                .disabled(!viewModel.canSignIn)
                .padding(Spacing.md)
        }
        .background(Color.canvas)
        .navigationBarTitleDisplayMode(.inline)
        .defaultFocus($focusedField, .email)
    }
}

#Preview("Light") {
    NavigationStack { VerifyEmailView(viewModel: OnboardingViewModel(authService: MockAuthService(), profileService: MockProfileService())) }
}

#Preview("Wrong password, Dark") {
    let viewModel = OnboardingViewModel(authService: MockAuthService(signInResult: .failure(.wrongPassword)), profileService: MockProfileService())
    viewModel.email = "ava@northlake.edu"
    viewModel.password = "not my password"
    return NavigationStack { VerifyEmailView(viewModel: viewModel) }
        .task { await viewModel.signIn() }
        .preferredColorScheme(.dark)
}

#Preview("Reset link sent") {
    let viewModel = OnboardingViewModel(authService: MockAuthService(), profileService: MockProfileService())
    viewModel.email = "ava@northlake.edu"
    return NavigationStack { VerifyEmailView(viewModel: viewModel) }
        .task { await viewModel.sendPasswordReset() }
}

#Preview("XXXL") {
    NavigationStack { VerifyEmailView(viewModel: OnboardingViewModel(authService: MockAuthService(), profileService: MockProfileService())) }
        .dynamicTypeSize(.accessibility5)
}
