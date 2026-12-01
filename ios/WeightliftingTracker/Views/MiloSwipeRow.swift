import SwiftUI
import UIKit

/// A row you swipe left to reveal Milo-style buttons (round icons with Jost labels), in place of
/// iOS's own swipe actions, which can't take the app's font. Only one row is open at a time
/// (`openID`); tapping the row or a button closes it.
struct MiloSwipeRow<ID: Hashable, Content: View>: View {
    struct Action: Identifiable {
        let title: String
        let systemImage: String
        let fill: Color
        let iconColor: Color
        let perform: () -> Void
        var id: String { title }
    }

    let id: ID
    @Binding var openID: ID?
    let actions: [Action]
    @ViewBuilder let content: Content

    @State private var dragX: CGFloat = 0

    private var revealWidth: CGFloat { CGFloat(actions.count) * 74 + 10 }
    private var isOpen: Bool { openID == id }
    private var offset: CGFloat { min(0, max(-revealWidth - 40, (isOpen ? -revealWidth : 0) + dragX)) }

    var body: some View {
        ZStack(alignment: .trailing) {
            HStack(spacing: 10) {
                ForEach(actions) { action in
                    button(action)
                }
            }
            .padding(.trailing, 6)
            .opacity(offset < -10 ? 1 : 0)

            content
                .offset(x: offset)
                .overlay {
                    // While open, tapping the row just closes it.
                    if isOpen {
                        Color.clear
                            .contentShape(Rectangle())
                            .offset(x: offset)
                            .onTapGesture { close() }
                    }
                }
        }
        .gesture(HorizontalSwipe(onChanged: { dragX = $0 }, onEnded: { translation in
            let final = (isOpen ? -revealWidth : 0) + translation
            withAnimation(.snappy(duration: 0.25)) {
                dragX = 0
                openID = final < -revealWidth / 2 ? id : (isOpen ? nil : openID)
            }
        }))
        .sensoryFeedback(.impact(weight: .light), trigger: isOpen)
    }

    private func close() {
        withAnimation(.snappy(duration: 0.25)) { openID = nil }
    }

    private func button(_ action: Action) -> some View {
        Button {
            close()
            action.perform()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: action.systemImage)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(action.iconColor)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(action.fill))
                Text(action.title)
                    .font(.custom(AppFont.main, size: 13, relativeTo: .caption))
                    .foregroundStyle(Theme.mainText)
            }
            .frame(width: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(PopupButtonStyle())
    }
}

/// A sideways swipe: UIKit's pan recogniser, only starting when the finger moves more across
/// than up or down, so the page still scrolls. Reports the horizontal distance moved.
struct HorizontalSwipe: UIGestureRecognizerRepresentable {
    let onChanged: (CGFloat) -> Void
    let onEnded: (CGFloat) -> Void

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y) * 1.2
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let x = recognizer.translation(in: recognizer.view).x
        switch recognizer.state {
        case .changed:
            onChanged(x)
        case .ended, .cancelled, .failed:
            onEnded(x)
        default:
            break
        }
    }
}
