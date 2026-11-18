import SwiftUI

/// One filter as a pill: a menu of choices, and once one is picked, the choice with its own clear button.
struct FilterPill<Choices: View>: View {
    let title: LocalizedStringResource
    let value: Text?
    let onClear: () -> Void
    @ViewBuilder let choices: () -> Choices

    var body: some View {
        HStack(spacing: 0) {
            Menu {
                choices()
            } label: {
                HStack(spacing: Spacing.xxs) {
                    value ?? Text(title)
                    if value == nil {
                        Image(systemName: "chevron.down").imageScale(.small).accessibilityHidden(true)
                    }
                }
                .padding(.leading, Spacing.sm)
                .padding(.trailing, value == nil ? Spacing.sm : Spacing.xxs)
                .frame(minHeight: Size.minTapTarget)
            }
            .accessibilityLabel(value.map { Text("\(Text(title)): \($0)") } ?? Text(title))
            if value != nil {
                Button(action: onClear) {
                    Image(systemName: "xmark.circle.fill")
                        .padding(.trailing, Spacing.xs)
                        .frame(minWidth: Size.minTapTarget, minHeight: Size.minTapTarget)
                }
                .accessibilityLabel(Text("Clear \(Text(title)) filter"))
            }
        }
        .font(.passdownSubheadlineEmphasized)
        .foregroundStyle(value == nil ? Color.ink : Color.brand)
        .background(value == nil ? Color.surface : Color.brandSoft, in: Capsule())
        .overlay {
            Capsule().strokeBorder(value == nil ? Color.line : Color.brand, lineWidth: Size.hairline)
        }
        .fixedSize()
    }
}

private struct FilterPillGallery: View {
    var body: some View {
        HStack(spacing: Spacing.xs) {
            FilterPill(title: "Category", value: nil, onClear: {}) { Button("Furniture") {} }
            FilterPill(title: "Price", value: Text("$40 or less"), onClear: {}) { Button("Free") {} }
        }
        .padding(Spacing.md)
    }
}

#Preview("Light") { FilterPillGallery() }
#Preview("Dark") { FilterPillGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { FilterPillGallery().dynamicTypeSize(.accessibility5) }
