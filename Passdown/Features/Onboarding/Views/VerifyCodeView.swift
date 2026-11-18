import SwiftUI

struct VerifyCodeView: View {
    @ObservedObject var viewModel: OnboardingViewModel

    @FocusState private var isCodeFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Check your inbox")
                        .passdownTitleStyle()
                        .accessibilityAddTraits(.isHeader)
                    Text("Enter the 6-digit code we sent to \(viewModel.normalizedEmail).")
                        .font(.passdownBody)
                        .foregroundStyle(Color.muted)
                }
                OneTimeCodeField(code: $viewModel.code, isFocused: $isCodeFocused)
                if let expiresAt = viewModel.codeExpiresAt {
                    CodeExpiryLabel(expiresAt: expiresAt)
                }
                if let error = viewModel.error {
                    CodeErrorCard(error: error, onTryAgain: tryAgain, onSendNewCode: resend)
                }
                ResendCodeButton(viewModel: viewModel, onResend: resend)
            }
            .padding(Spacing.md)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Verify") { Task { await viewModel.verifyCode() } }
                .buttonStyle(.primary(isLoading: viewModel.isLoading))
                .disabled(!viewModel.canVerify)
                .padding(Spacing.md)
        }
        .background(Color.canvas)
        .navigationBarTitleDisplayMode(.inline)
        .defaultFocus($isCodeFocused, true)
    }

    private func tryAgain() {
        viewModel.clearCode()
        isCodeFocused = true
    }

    private func resend() {
        Task { await viewModel.resendCode() }
        isCodeFocused = true
    }
}

/// Six digit boxes drawn over one real text field, so autofill and VoiceOver see a single field.
private struct OneTimeCodeField: View {
    @Binding var code: String
    var isFocused: FocusState<Bool>.Binding

    @ScaledMetric(relativeTo: .title) private var boxHeight = Size.codeDigitBox

    var body: some View {
        ZStack {
            TextField(text: $code) { Text("Verification code") }
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .focused(isFocused)
                .foregroundStyle(.clear)
                .tint(.clear)
                .frame(maxWidth: .infinity, minHeight: boxHeight)
                .accessibilityLabel(Text("Verification code"))
            HStack(spacing: Spacing.xs) {
                ForEach(0..<OnboardingViewModel.codeLength, id: \.self) { index in
                    CodeDigitBox(digit: digit(at: index), isCurrent: index == code.count && isFocused.wrappedValue)
                        .frame(height: boxHeight)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func digit(at index: Int) -> String {
        let digits = Array(code)
        return index < digits.count ? String(digits[index]) : ""
    }
}

private struct CodeDigitBox: View {
    let digit: String
    let isCurrent: Bool

    var body: some View {
        Text(verbatim: digit)
            .font(.passdownTitle2)
            .monospacedDigit()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.sm))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.sm)
                    .strokeBorder(isCurrent ? Color.brand : Color.line, lineWidth: Size.hairline)
            }
    }
}

private struct CodeExpiryLabel: View {
    let expiresAt: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Group {
                if context.date < expiresAt {
                    Text("Code expires in \(Text(timerInterval: context.date...expiresAt, countsDown: true))")
                } else {
                    Text("This code has expired.")
                }
            }
            .font(.passdownFootnote)
            .foregroundStyle(Color.muted)
        }
    }
}

private struct CodeErrorCard: View {
    let error: AuthError
    let onTryAgain: () -> Void
    let onSendNewCode: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            NoticeCard(
                kind: error == .expiredCode ? .warning : .danger,
                title: error == .expiredCode ? "Expired code" : "Invalid code",
                message: "\(error.localizedDescription)"
            )
            if error == .expiredCode {
                Button("Send a new code", action: onSendNewCode).buttonStyle(.secondary)
            } else {
                Button("Try again", action: onTryAgain).buttonStyle(.secondary)
            }
        }
    }
}

private struct ResendCodeButton: View {
    @ObservedObject var viewModel: OnboardingViewModel
    let onResend: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let secondsLeft = viewModel.secondsUntilResend(at: context.date)
            Button(action: onResend) {
                if secondsLeft > 0 {
                    Text("Resend code in \(secondsLeft)s")
                } else {
                    Text("Resend code")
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
private func previewViewModel(error: AuthError?) -> OnboardingViewModel {
    let authService = MockAuthService(verifyResult: error.map { .failure($0) } ?? .success(nil))
    let viewModel = OnboardingViewModel(authService: authService, profileService: MockProfileService())
    viewModel.email = "ava@northlake.edu"
    viewModel.code = "482106"
    return viewModel
}

#Preview("Light") {
    let viewModel = previewViewModel(error: nil)
    NavigationStack { VerifyCodeView(viewModel: viewModel) }
        .task { await viewModel.sendCode() }
}

#Preview("Invalid, Dark") {
    let viewModel = previewViewModel(error: .invalidCode)
    NavigationStack { VerifyCodeView(viewModel: viewModel) }
        .task {
            await viewModel.sendCode()
            await viewModel.verifyCode()
        }
        .preferredColorScheme(.dark)
}

#Preview("Expired, XXXL") {
    let viewModel = previewViewModel(error: .expiredCode)
    NavigationStack { VerifyCodeView(viewModel: viewModel) }
        .task {
            await viewModel.sendCode()
            await viewModel.verifyCode()
        }
        .dynamicTypeSize(.accessibility5)
}
