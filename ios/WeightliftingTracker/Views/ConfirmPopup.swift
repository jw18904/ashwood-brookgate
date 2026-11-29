import SwiftUI

/// A white card over a blurred screen: Jost title, serif message, an optional text field,
/// and one or two buttons. Present it with `.fullScreenCover` and
/// `.presentationBackground(.ultraThinMaterial)`, toggled inside `withoutAnimation { }`
/// so it appears in place rather than sliding up.
///
/// - Destructive (Finish, Discard, Delete): the red action on the left, the safe choice
///   in solid black on the right.
/// - Not destructive (Save): Cancel on the left, the action in solid black on the right.
/// - No `confirmTitle`: just one black button (`cancelTitle`, e.g. "OK").
struct ConfirmPopup: View {
    let title: String
    let message: String
    /// A text field shown under the message, e.g. for naming a routine.
    var field: (placeholder: String, text: Binding<String>)? = nil
    var confirmTitle: String? = nil
    var confirmIsDestructive = true
    var cancelTitle = "Resume"
    var onConfirm: () -> Void = {}
    let onResume: () -> Void

    @State private var shown = false
    @FocusState private var fieldFocused: Bool

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.2 : 0)
                .ignoresSafeArea()
                .onTapGesture(perform: onResume)

            VStack(spacing: 10) {
                Text(title)
                    .font(.custom(AppFont.main, size: 28, relativeTo: .title))
                    .foregroundStyle(.black)
                    .multilineTextAlignment(.center)
                Text(message)
                    .font(.custom(AppFont.small, size: 21, relativeTo: .body))
                    .foregroundStyle(.black.opacity(0.75))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if let field {
                    TextField("", text: field.text,
                              prompt: Text(field.placeholder).foregroundStyle(.black.opacity(0.35)))
                        .font(.custom(AppFont.main, size: 18, relativeTo: .body))
                        .foregroundStyle(.black)
                        .tint(.black)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(.black.opacity(0.06)))
                        .focused($fieldFocused)
                        .submitLabel(.done)
                        .onSubmit(onConfirm)
                        .padding(.top, 8)
                }

                buttons
                    .padding(.top, 12)
            }
            .padding(.horizontal, 22)
            .padding(.top, 28)
            .padding(.bottom, 22)
            .background(RoundedRectangle(cornerRadius: 34, style: .continuous).fill(.white))
            .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
            .padding(.horizontal, 28)
            .scaleEffect(shown ? 1 : 0.85)
            .opacity(shown ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.72)) { shown = true }
            if field != nil { fieldFocused = true }
        }
        .sensoryFeedback(confirmIsDestructive ? .warning : .impact(weight: .light), trigger: shown)
    }

    @ViewBuilder
    private var buttons: some View {
        if let confirmTitle {
            HStack(spacing: 10) {
                if confirmIsDestructive {
                    popupButton(confirmTitle, text: .red, fill: Color.red.opacity(0.1), action: onConfirm)
                    popupButton(cancelTitle, text: .white, fill: .black, action: onResume)
                } else {
                    popupButton(cancelTitle, text: .black, fill: Color.black.opacity(0.06), action: onResume)
                    popupButton(confirmTitle, text: .white, fill: .black, action: onConfirm)
                }
            }
        } else {
            popupButton(cancelTitle, text: .white, fill: .black, action: onResume)
        }
    }

    private func popupButton(_ title: String, text: Color, fill: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.appFont(.headline))
                .foregroundStyle(text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(Capsule().fill(fill))
                .contentShape(Capsule())
        }
        .buttonStyle(PopupButtonStyle())
    }
}

/// Shrinks slightly while pressed.
struct PopupButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Runs `change` with animations off: used to show or hide a ConfirmPopup in place over the blur.
func withoutAnimation(_ change: () -> Void) {
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction, change)
}
