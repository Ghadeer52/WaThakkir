import SwiftUI

/// Stacked primary and secondary buttons.
struct ChoiceButtons: View {
    let primaryTitle: String
    let secondaryTitle: String
    let onPrimary: () -> Void
    let onSecondary: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Button(action: {
                VoiceLines.play(VoiceLines.line(primaryTitle))
                onPrimary()
            }) {
                Text(LocalizedStringKey(primaryTitle))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
            }
            .tint(.white)

            Button(action: {
                VoiceLines.play(VoiceLines.line(secondaryTitle))
                onSecondary()
            }) {
                Text(LocalizedStringKey(secondaryTitle))
                    .frame(maxWidth: .infinity)
            }
            .tint(Color.secondaryButton)
        }
        .buttonStyle(.borderedProminent)
    }
}
