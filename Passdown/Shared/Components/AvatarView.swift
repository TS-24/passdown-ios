import SwiftUI

/// Initials in a soft circle. Decorative: the name always appears next to it.
struct AvatarView: View {
    let initials: String
    var size: CGFloat = Size.avatarSmall

    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        Text(verbatim: initials)
            .font(size >= Size.avatarLarge ? .passdownTitle : .passdownSubheadlineEmphasized)
            .foregroundStyle(Color.trust)
            .frame(width: size * scale, height: size * scale)
            .background(Color.trustSoft, in: Circle())
            .accessibilityHidden(true)
    }
}

private struct AvatarGallery: View {
    var body: some View {
        HStack(spacing: Spacing.md) {
            AvatarView(initials: "JM")
            AvatarView(initials: "EW", size: Size.avatarLarge)
        }
        .padding(Spacing.md)
    }
}

#Preview("Light") { AvatarGallery() }
#Preview("Dark") { AvatarGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { AvatarGallery().dynamicTypeSize(.accessibility5) }
