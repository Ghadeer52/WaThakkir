import SwiftUI

/// Stacked primary and secondary buttons.
struct ChoiceButtons: View {
    let primaryTitle: LocalizedStringKey
    let secondaryTitle: LocalizedStringKey
    let onPrimary: () -> Void
    let onSecondary: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Button(action: onPrimary) {
                Text(primaryTitle)
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
            }
            .tint(.white)

            Button(action: onSecondary) {
                Text(secondaryTitle)
                    .frame(maxWidth: .infinity)
            }
            .tint(Color.secondaryButton)
        }
        .buttonStyle(.borderedProminent)
    }
}
