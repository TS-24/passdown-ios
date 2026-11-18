import SwiftUI

/// A radio-style card row: account type, meetup place, report reason.
struct SelectableRow: View {
    let title: Text
    var subtitle: Text?
    var systemImage: String?
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.sm) {
                // The icon is decorative; at accessibility sizes its width goes to the words instead.
                if let systemImage, !dynamicTypeSize.isAccessibilitySize {
                    Image(systemName: systemImage)
                        .font(.passdownHeadline)
                        .foregroundStyle(Color.brand)
                        .frame(minWidth: Size.avatarSmall)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    title
                        .font(.passdownHeadline)
                        .foregroundStyle(Color.ink)
                    if let subtitle {
                        subtitle
                            .font(.passdownSubheadline)
                            .foregroundStyle(Color.muted)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Spacing.xs)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .imageScale(.large)
                    .foregroundStyle(isSelected ? Color.brand : Color.muted)
                    .accessibilityHidden(true)
            }
            .padding(Spacing.md)
            .frame(minHeight: Size.minTapTarget)
            .background(isSelected ? Color.brandSoft : Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.md)
                    .strokeBorder(isSelected ? Color.brand : Color.line, lineWidth: Size.hairline)
            }
            .contentShape(RoundedRectangle(cornerRadius: Radius.md))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SelectableRowGallery: View {
    @State private var selection = 0

    var body: some View {
        VStack(spacing: Spacing.sm) {
            SelectableRow(
                title: Text("Student"),
                subtitle: Text("Verify with your school email."),
                systemImage: "graduationcap",
                isSelected: selection == 0
            ) { selection = 0 }
            SelectableRow(
                title: Text("Community member"),
                subtitle: Text("Verify your phone and identity."),
                systemImage: "house",
                isSelected: selection == 1
            ) { selection = 1 }
            SelectableRow(title: Text("Suspected scam"), isSelected: selection == 2) { selection = 2 }
        }
        .padding(Spacing.md)
        .background(Color.canvas)
    }
}

#Preview("Light") { SelectableRowGallery() }
#Preview("Dark") { SelectableRowGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { ScrollView { SelectableRowGallery() }.dynamicTypeSize(.accessibility5) }
