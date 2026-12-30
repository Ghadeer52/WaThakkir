import SwiftUI
import UIKit

// يعرف إذا المستخدم سحب الشيت لتحت وهو مقفول بـ interactiveDismissDisabled
struct SwipeDismissAttempt: UIViewControllerRepresentable {
    let onAttempt: () -> Void

    func makeUIViewController(context: Context) -> Controller {
        Controller(onAttempt: onAttempt)
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.onAttempt = onAttempt
    }

    final class Controller: UIViewController, UIAdaptivePresentationControllerDelegate {
        var onAttempt: () -> Void
        private weak var original: UIAdaptivePresentationControllerDelegate?

        init(onAttempt: @escaping () -> Void) {
            self.onAttempt = onAttempt
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            var sheet: UIViewController = self
            while let parent = sheet.parent { sheet = parent }
            guard let presentation = sheet.presentationController,
                  presentation.delegate !== self else { return }
            original = presentation.delegate
            presentation.delegate = self
        }

        func presentationControllerDidAttemptToDismiss(_ presentation: UIPresentationController) {
            onAttempt()
            original?.presentationControllerDidAttemptToDismiss?(presentation)
        }

        func presentationControllerShouldDismiss(_ presentation: UIPresentationController) -> Bool {
            original?.presentationControllerShouldDismiss?(presentation) ?? true
        }

        func presentationControllerWillDismiss(_ presentation: UIPresentationController) {
            original?.presentationControllerWillDismiss?(presentation)
        }

        func presentationControllerDidDismiss(_ presentation: UIPresentationController) {
            original?.presentationControllerDidDismiss?(presentation)
        }
    }
}
