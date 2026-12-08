import SwiftUI

struct ItemStepView: View {
    @ObservedObject var viewModel: CreateListingViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            CreateStepHeader(title: "What are you passing down?", subtitle: "Name it the way someone would search for it.")
            TextField(text: $viewModel.draft.title) { Text("Item name") }
                .textFieldStyle(.passdown)
                .accessibilityLabel(Text("Item name"))
            SectionLabel("Category")
            CategoryGrid(selection: $viewModel.draft.category)
            SectionLabel("Pickup spot")
            PickupSpotList(areas: viewModel.campus?.areas ?? [], selection: $viewModel.draft.pickupAreaID)
        }
    }
}

struct SectionLabel: View {
    let title: LocalizedStringResource

    init(_ title: LocalizedStringResource) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.passdownTitle2)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct CategoryGrid: View {
    @Binding var selection: ListingCategory?

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Size.categoryTileMinWidth), spacing: Spacing.xs)], spacing: Spacing.xs) {
            ForEach(ListingCategory.allCases, id: \.self) { category in
                CategoryTile(category: category, isSelected: selection == category) {
                    selection = category
                }
            }
        }
    }
}

private struct CategoryTile: View {
    let category: ListingCategory
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Spacing.xs) {
                Image(systemName: category.systemImage)
                    .font(.passdownTitle2)
                    .accessibilityHidden(true)
                Text(category.displayName)
                    .font(.passdownSubheadlineEmphasized)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(isSelected ? Color.onBrand : Color.ink)
            .frame(maxWidth: .infinity, minHeight: Size.thumbnail)
            .padding(Spacing.sm)
            .background(isSelected ? Color.brand : Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.md).strokeBorder(isSelected ? Color.clear : Color.line, lineWidth: Size.hairline)
            }
            .contentShape(RoundedRectangle(cornerRadius: Radius.md))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct PickupSpotList: View {
    let areas: [CampusArea]
    @Binding var selection: UUID?

    var body: some View {
        if areas.isEmpty {
            ProgressView().frame(maxWidth: .infinity)
        } else {
            VStack(spacing: Spacing.xs) {
                ForEach(areas) { area in
                    SelectableRow(title: Text(verbatim: area.name), systemImage: "mappin.and.ellipse", isSelected: selection == area.id) {
                        selection = area.id
                    }
                }
            }
        }
    }
}
