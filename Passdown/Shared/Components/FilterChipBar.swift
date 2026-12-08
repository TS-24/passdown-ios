import SwiftUI

struct FilterChip<Value: Hashable>: Identifiable {
    let value: Value
    let title: Text

    var id: Value { value }
}

/// A horizontally scrolling row of single-select filter chips.
struct FilterChipBar<Value: Hashable>: View {
    let chips: [FilterChip<Value>]
    @Binding var selection: Value

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.xs) {
                ForEach(chips) { chip in
                    FilterChipButton(title: chip.title, isSelected: chip.value == selection) {
                        selection = chip.value
                    }
                }
            }
            .padding(.horizontal, Spacing.md)
        }
        .scrollIndicators(.hidden)
    }
}

private struct FilterChipButton: View {
    let title: Text
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            title
                .font(.passdownSubheadlineEmphasized)
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: Size.minTapTarget)
                .foregroundStyle(isSelected ? Color.onBrand : Color.ink)
                .background(isSelected ? Color.brand : Color.surface, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(isSelected ? Color.clear : Color.line, lineWidth: Size.hairline)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct FilterChipBarGallery: View {
    @State private var selection = "all"

    var body: some View {
        FilterChipBar(
            chips: [
                FilterChip(value: "all", title: Text("All")),
                FilterChip(value: "free", title: Text("Free")),
                FilterChip(value: "appliances", title: Text("Appliances")),
                FilterChip(value: "furniture", title: Text("Furniture")),
                FilterChip(value: "storage", title: Text("Storage")),
            ],
            selection: $selection
        )
        .padding(.vertical, Spacing.md)
        .background(Color.canvas)
    }
}

#Preview("Light") { FilterChipBarGallery() }
#Preview("Dark") { FilterChipBarGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { FilterChipBarGallery().dynamicTypeSize(.accessibility5) }
