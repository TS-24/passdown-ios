import SwiftUI

/// A person next to a listing, offer, or chat: avatar, name, verification, and an optional rating.
struct UserSummaryRow: View {
    let user: UserSummary
    var trailing: Text?
    var showsChevron = true

    var body: some View {
        HStack(spacing: Spacing.sm) {
            AvatarView(initials: user.initials)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: user.displayName)
                    .font(.passdownHeadline)
                    .foregroundStyle(Color.ink)
                VerificationBadge(level: user.verification)
            }
            Spacer(minLength: Spacing.xs)
            if let trailing {
                trailing
                    .font(.passdownSubheadlineEmphasized)
                    .foregroundStyle(Color.ink)
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: Size.minTapTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct UserSummaryRowGallery: View {
    var body: some View {
        VStack(spacing: 0) {
            UserSummaryRow(user: UserSummary(PreviewData.jordan), trailing: Text("4.9 ★"))
            Divider()
            UserSummaryRow(user: UserSummary(PreviewData.ava), showsChevron: false)
        }
        .padding(Spacing.md)
    }
}

#Preview("Light") { UserSummaryRowGallery() }
#Preview("Dark") { UserSummaryRowGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { UserSummaryRowGallery().dynamicTypeSize(.accessibility5) }
