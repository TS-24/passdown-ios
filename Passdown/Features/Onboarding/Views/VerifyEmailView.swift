import SwiftUI

struct VerifyEmailView: View {
    @ObservedObject var viewModel: OnboardingViewModel

    @FocusState private var isEmailFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Verify your school email")
                        .passdownTitleStyle()
                        .accessibilityAddTraits(.isHeader)
                    Text("We'll send a 6-digit code to your campus address. Only verified students can see listings.")
                        .font(.passdownBody)
                        .foregroundStyle(Color.muted)
                }
                TextField("you@school.edu", text: $viewModel.email)
                    .textFieldStyle(.passdown)
                    .textContentType(.emailAddress)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.send)
                    .focused($isEmailFocused)
                    .onSubmit { Task { await viewModel.sendCode() } }
                    .accessibilityLabel(Text("School email"))
                if let error = viewModel.error {
                    NoticeCard(kind: .danger, message: "\(error.localizedDescription)")
                }
                NoticeCard(kind: .info, message: "Your email is never shown to other students.")
            }
            .padding(Spacing.md)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Send code") { Task { await viewModel.sendCode() } }
                .buttonStyle(.primary(isLoading: viewModel.isLoading))
                .disabled(!viewModel.isEmailValid)
                .padding(Spacing.md)
        }
        .background(Color.canvas)
        .navigationBarTitleDisplayMode(.inline)
        .defaultFocus($isEmailFocused, true)
    }
}

#Preview("Light") {
    NavigationStack { VerifyEmailView(viewModel: OnboardingViewModel(authService: MockAuthService(), profileService: MockProfileService())) }
}

#Preview("Error, Dark") {
    let viewModel = OnboardingViewModel(authService: MockAuthService(sendError: .domainNotAllowed), profileService: MockProfileService())
    viewModel.email = "ava@gmail.com"
    return NavigationStack { VerifyEmailView(viewModel: viewModel) }
        .task { await viewModel.sendCode() }
        .preferredColorScheme(.dark)
}

#Preview("XXXL") {
    NavigationStack { VerifyEmailView(viewModel: OnboardingViewModel(authService: MockAuthService(), profileService: MockProfileService())) }
        .dynamicTypeSize(.accessibility5)
}
