import SwiftUI

/// "How will you join?": student or community member, since the account type decides what you can do.
struct AccountTypeView: View {
    let onStudent: () -> Void
    let onCommunity: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Welcome to Passdown")
                        .font(.passdownSubheadlineEmphasized)
                        .foregroundStyle(Color.brand)
                    Text("How will you join?")
                        .passdownTitleStyle()
                        .accessibilityAddTraits(.isHeader)
                    Text("Your account type controls what you can see and do.")
                        .font(.passdownBody)
                        .foregroundStyle(Color.muted)
                }
                AccountChoiceRow(systemImage: "person.crop.circle", tint: .brand, softTint: .brandSoft, title: "I'm a student", subtitle: "List, claim, sell, and trade on campus", action: onStudent)
                AccountChoiceRow(systemImage: "house", tint: .trust, softTint: .trustSoft, title: "I'm a community member", subtitle: "Browse shared listings, claim, or offer cash", action: onCommunity)
                NoticeCard(kind: .info, message: "Community members must verify before they can offer or message. They can't list or trade their own items yet.")
            }
            .padding(Spacing.md)
        }
        .background(Color.canvas)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct AccountChoiceRow: View {
    let systemImage: String
    let tint: Color
    let softTint: Color
    let title: LocalizedStringResource
    let subtitle: LocalizedStringResource
    let action: () -> Void

    @ScaledMetric(relativeTo: .headline) private var iconSize: CGFloat = 44

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: systemImage)
                    .font(.passdownTitle2)
                    .foregroundStyle(tint)
                    .frame(width: iconSize, height: iconSize)
                    .background(softTint, in: RoundedRectangle(cornerRadius: Radius.sm))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(title).font(.passdownHeadline).foregroundStyle(Color.ink)
                    Text(subtitle).font(.passdownSubheadline).foregroundStyle(Color.muted)
                }
                Spacer(minLength: Spacing.xs)
                Image(systemName: "chevron.right")
                    .foregroundStyle(Color.muted)
                    .accessibilityHidden(true)
            }
            .padding(Spacing.md)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
            .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Color.line, lineWidth: Size.hairline) }
        }
        .buttonStyle(.plain)
    }
}

#Preview("Light") { NavigationStack { AccountTypeView(onStudent: {}, onCommunity: {}) } }
#Preview("Dark") { NavigationStack { AccountTypeView(onStudent: {}, onCommunity: {}) }.preferredColorScheme(.dark) }
#Preview("XXXL") { NavigationStack { AccountTypeView(onStudent: {}, onCommunity: {}) }.dynamicTypeSize(.accessibility5) }
