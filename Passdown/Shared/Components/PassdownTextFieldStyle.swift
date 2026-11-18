import SwiftUI

/// Rounded input on a card surface with a hairline border.
struct PassdownTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .font(.passdownBody)
            .padding(.horizontal, Spacing.md)
            .frame(minHeight: Size.buttonHeight)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.sm))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(Color.line, lineWidth: Size.hairline)
            }
    }
}

extension TextFieldStyle where Self == PassdownTextFieldStyle {
    static var passdown: PassdownTextFieldStyle { PassdownTextFieldStyle() }
}

#Preview("Light") {
    TextField("you@school.edu", text: .constant("")).textFieldStyle(.passdown).padding(Spacing.md)
}

#Preview("Dark") {
    TextField("you@school.edu", text: .constant("ava@northlake.edu")).textFieldStyle(.passdown).padding(Spacing.md)
        .preferredColorScheme(.dark)
}

#Preview("XXXL") {
    TextField("you@school.edu", text: .constant("")).textFieldStyle(.passdown).padding(Spacing.md)
        .dynamicTypeSize(.accessibility5)
}
