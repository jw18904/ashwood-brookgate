import SwiftUI

extension Notification.Name {
    /// Closes any open Milo keypad (e.g. when a set is logged, or another number is tapped).
    static let miloKeypadShouldClose = Notification.Name("miloKeypadShouldClose")
}

extension EnvironmentValues {
    /// The label of the tile a stepper sits in ("Reps", "Weight"), shown at the top of Milo's keypad.
    @Entry var keypadTitle: String = ""
}

/// Milo's own number pad, used instead of the iOS keyboard for sets, reps, weights and minutes:
/// big Jost keys on white, the value being typed at the top, and a black Done. It opens in a
/// short sheet (`.miloKeypad(…)`), leaving the screen behind it usable, and typing replaces the
/// current value (shown faded until the first key).
struct MiloKeypad: View {
    let title: String
    let hint: String
    let unit: String?
    let allowsDecimal: Bool
    let maxLength: Int
    @Binding var typed: String
    let onDone: () -> Void

    /// Keypads on screen (at most one, but one may still be closing as another opens).
    static var openCount = 0
    static let height: CGFloat = 440

    /// Opens a keypad, first closing any other that's open.
    static func open(_ show: @escaping () -> Void) {
        guard openCount > 0 else {
            show()
            return
        }
        NotificationCenter.default.post(name: .miloKeypadShouldClose, object: nil)
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            show()
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(title.isEmpty ? "Enter a number" : title)
                    .font(.custom(AppFont.small, size: 26, relativeTo: .title3))
                    .foregroundStyle(.black)
                    .lineLimit(1)
                Spacer(minLength: 8)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(typed.isEmpty ? hint : typed)
                        .font(.custom(AppFont.main, size: 40, relativeTo: .largeTitle))
                        .foregroundStyle(typed.isEmpty ? Theme.mainText.opacity(0.5) : Theme.mainText)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    if let unit {
                        Text(unit)
                            .font(.custom(AppFont.small, size: 22, relativeTo: .title3))
                            .foregroundStyle(.black)
                    }
                }
            }
            .accessibilityElement(children: .combine)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(1...9, id: \.self) { digit in
                    key("\(digit)")
                }
                if allowsDecimal {
                    key(".")
                } else {
                    Color.clear.frame(height: 56)
                }
                key("0")
                Button(action: deleteLast) {
                    Image(systemName: "delete.left")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.55)))
                        .contentShape(RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(PopupButtonStyle())
                .accessibilityLabel("Delete")
            }

            Button(action: onDone) {
                Text("Done")
                    .font(.appFont(.headline))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Capsule().fill(.black))
                    .contentShape(Capsule())
            }
            .buttonStyle(PopupButtonStyle())

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .sensoryFeedback(.selection, trigger: typed)
        .onAppear { Self.openCount += 1 }
        .onDisappear { Self.openCount -= 1 }
    }

    private func key(_ symbol: String) -> some View {
        Button {
            press(symbol)
        } label: {
            Text(symbol)
                .font(.custom(AppFont.main, size: 28, relativeTo: .title))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white))
                .contentShape(RoundedRectangle(cornerRadius: 18))
        }
        .buttonStyle(PopupButtonStyle())
    }

    private func press(_ symbol: String) {
        if symbol == "." {
            guard allowsDecimal, !typed.contains(".") else { return }
            typed = typed.isEmpty ? "0." : typed + "."
        } else if typed == "0" {
            typed = symbol
        } else if typed.count < maxLength {
            typed += symbol
        }
    }

    private func deleteLast() {
        if !typed.isEmpty { typed.removeLast() }
    }
}

extension View {
    /// Shows Milo's keypad in a short sheet while `isPresented` is true. `onClose` runs once it's gone.
    func miloKeypad(isPresented: Binding<Bool>, title: String, hint: String, unit: String?,
                    allowsDecimal: Bool, maxLength: Int, typed: Binding<String>,
                    onClose: @escaping () -> Void = {}) -> some View {
        sheet(isPresented: isPresented, onDismiss: onClose) {
            MiloKeypad(title: title, hint: hint, unit: unit, allowsDecimal: allowsDecimal,
                       maxLength: maxLength, typed: typed) { isPresented.wrappedValue = false }
                .presentationDetents([.height(MiloKeypad.height)])
                .presentationBackground(Theme.background)
                .presentationBackgroundInteraction(.enabled)
                .presentationCornerRadius(34)
        }
        .onReceive(NotificationCenter.default.publisher(for: .miloKeypadShouldClose)) { _ in
            if isPresented.wrappedValue { isPresented.wrappedValue = false }
        }
    }
}
