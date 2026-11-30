import SwiftUI

/// The ⋯ button during a workout: a white card over the blurred screen, like the other pop-ups,
/// with the rest time between sets, Order & supersets, Discard workout and Done.
/// Present it with `.fullScreenCover` and `.presentationBackground(.ultraThinMaterial)`,
/// toggled inside `withoutAnimation { }`.
struct WorkoutOptionsPopup: View {
    @Binding var restChoice: Int
    let onOrder: () -> Void
    let onDiscard: () -> Void
    let onClose: () -> Void

    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.2 : 0)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(spacing: 18) {
                Text("Workout options")
                    .font(.custom(AppFont.main, size: 28, relativeTo: .title))
                    .foregroundStyle(.black)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Rest between sets")
                        .font(.custom(AppFont.small, size: 21, relativeTo: .body))
                        .foregroundStyle(.black.opacity(0.75))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)], spacing: 8) {
                        ForEach(RestTimer.choiceOptions, id: \.self) { seconds in
                            restChip(seconds)
                        }
                    }
                    Text(restChoice == 0 ? "Auto rests longer after heavy, big lifts and shorter after lighter ones."
                         : "The same rest after every set.")
                        .font(.custom(AppFont.small, size: 16, relativeTo: .footnote))
                        .foregroundStyle(.black.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(spacing: 10) {
                    optionButton("Order & supersets", systemImage: "arrow.up.arrow.down",
                                 text: .black, fill: Color.black.opacity(0.06), action: onOrder)
                    optionButton("Discard workout", systemImage: "trash",
                                 text: .red, fill: Color.red.opacity(0.1), action: onDiscard)
                    optionButton("Done", systemImage: nil, text: .white, fill: .black, action: onClose)
                }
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
        }
        .sensoryFeedback(.impact(weight: .light), trigger: shown)
        .sensoryFeedback(.selection, trigger: restChoice)
    }

    private func restChip(_ seconds: Int) -> some View {
        let isOn = restChoice == seconds
        return Button {
            withAnimation(.snappy(duration: 0.2)) { restChoice = seconds }
        } label: {
            Text(seconds == 0 ? "Auto" : RestTimer.label(for: seconds))
                .font(.custom(AppFont.main, size: 15, relativeTo: .subheadline))
                .foregroundStyle(isOn ? .white : .black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Capsule().fill(isOn ? Color.black : Color.black.opacity(0.06)))
                .contentShape(Capsule())
        }
        .buttonStyle(PopupButtonStyle())
        .accessibilityLabel(seconds == 0 ? "Auto rest" : "Rest \(RestTimer.label(for: seconds))")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func optionButton(_ title: String, systemImage: String?, text: Color, fill: Color,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 15, weight: .bold))
                }
                Text(title)
                    .font(.appFont(.headline))
            }
            .foregroundStyle(text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Capsule().fill(fill))
            .contentShape(Capsule())
        }
        .buttonStyle(PopupButtonStyle())
    }
}

#Preview {
    WorkoutOptionsPopup(restChoice: .constant(0), onOrder: {}, onDiscard: {}, onClose: {})
        .background(Theme.background)
}
