import SwiftUI

extension View {
    /// Shows the screen as it is when it fits, and scrolls it when large text
    /// makes it taller than the watch, so the buttons can always be reached.
    func scrollsWhenTall() -> some View {
        ViewThatFits(in: .vertical) {
            self

            ScrollView {
                self
            }
        }
    }
}
