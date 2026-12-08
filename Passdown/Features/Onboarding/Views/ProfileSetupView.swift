import SwiftUI

struct ProfileSetupView: View {
    @ObservedObject var viewModel: OnboardingViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Set up your profile")
                        .passdownTitleStyle()
                        .accessibilityAddTraits(.isHeader)
                    Text("Other students see your first name and last initial, like \"Ava L.\"")
                        .font(.passdownBody)
                        .foregroundStyle(Color.muted)
                }
                TextField(text: $viewModel.firstName) { Text("First name") }
                    .textFieldStyle(.passdown)
                    .textContentType(.givenName)
                    .accessibilityLabel(Text("First name"))
                TextField(text: $viewModel.lastInitial) { Text("Last initial") }
                    .textFieldStyle(.passdown)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .accessibilityLabel(Text("Last initial"))
                ClassYearPicker(selection: $viewModel.classYear, years: viewModel.classYearOptions)
                if let error = viewModel.error {
                    NoticeCard(kind: .danger, message: "\(error.localizedDescription)")
                }
            }
            .padding(Spacing.md)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Continue") { Task { await viewModel.saveProfile() } }
                .buttonStyle(.primary(isLoading: viewModel.isLoading))
                .disabled(!viewModel.canSaveProfile)
                .padding(Spacing.md)
        }
        .background(Color.canvas)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ClassYearPicker: View {
    @Binding var selection: Int?
    let years: [Int]

    var body: some View {
        LabeledContent {
            Picker(selection: $selection) {
                Text("Prefer not to say").tag(Int?.none)
                ForEach(years, id: \.self) { year in
                    Text(verbatim: "\(year)").tag(Int?.some(year))
                }
            } label: {
                Text("Class year")
            }
            .pickerStyle(.menu)
            .tint(Color.brand)
        } label: {
            Text("Class year (optional)").font(.passdownBody)
        }
        .padding(.horizontal, Spacing.md)
        .frame(minHeight: Size.buttonHeight)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.sm))
    }
}

#Preview("Light") {
    NavigationStack { ProfileSetupView(viewModel: OnboardingViewModel(authService: MockAuthService(), profileService: MockProfileService())) }
}

#Preview("Dark") {
    NavigationStack { ProfileSetupView(viewModel: OnboardingViewModel(authService: MockAuthService(), profileService: MockProfileService())) }
        .preferredColorScheme(.dark)
}

#Preview("XXXL") {
    NavigationStack { ProfileSetupView(viewModel: OnboardingViewModel(authService: MockAuthService(), profileService: MockProfileService())) }
        .dynamicTypeSize(.accessibility5)
}
