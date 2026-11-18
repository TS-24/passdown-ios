import SwiftUI

struct VerifiedView: View {
    let firstName: String
    let onStart: () -> Void

    var body: some View {
        ResultScreen(
            tone: .success,
            systemImage: "checkmark.shield",
            title: Text("You're campus verified"),
            message: Text("Welcome, \(firstName). You can now browse and post with students on your campus.")
        ) {
            Button("Start exploring", action: onStart).buttonStyle(.primary)
        }
        .navigationBarBackButtonHidden()
    }
}

#Preview("Light") { VerifiedView(firstName: "Ava") {} }
#Preview("Dark") { VerifiedView(firstName: "Ava") {}.preferredColorScheme(.dark) }
#Preview("XXXL") { VerifiedView(firstName: "Ava") {}.dynamicTypeSize(.accessibility5) }
