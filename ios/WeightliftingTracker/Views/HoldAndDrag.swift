import SwiftUI
import UIKit

/// Hold for a moment, then drag: UIKit's long-press recogniser, which tracks the finger once it
/// has fired. Unlike a SwiftUI drag gesture it doesn't claim the touch straight away, so a quick
/// swipe still scrolls the page; only a press held still for `minimumDuration` picks something up.
/// Reports the vertical distance moved since the press began, then the end.
struct HoldAndDrag: UIGestureRecognizerRepresentable {
    var minimumDuration: TimeInterval = 0.3
    var isEnabled = true
    let onChanged: (CGFloat) -> Void
    let onEnded: () -> Void

    final class Recognizer: UILongPressGestureRecognizer {
        var startY: CGFloat = 0
    }

    func makeUIGestureRecognizer(context: Context) -> Recognizer {
        let recognizer = Recognizer()
        recognizer.minimumPressDuration = minimumDuration
        recognizer.isEnabled = isEnabled
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: Recognizer, context: Context) {
        recognizer.minimumPressDuration = minimumDuration
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: Recognizer, context: Context) {
        let y = recognizer.location(in: recognizer.view?.window).y
        switch recognizer.state {
        case .began:
            recognizer.startY = y
            onChanged(0)
        case .changed:
            onChanged(y - recognizer.startY)
        case .ended, .cancelled, .failed:
            onEnded()
        default:
            break
        }
    }
}
