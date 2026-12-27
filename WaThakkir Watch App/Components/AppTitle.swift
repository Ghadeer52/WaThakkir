import SwiftUI

extension View {
    /// Shows the app name in the top bar.
    func appTitle() -> some View {
        toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Text("وذكر")
                    .foregroundStyle(Color.gold)
            }
        }
    }
}
