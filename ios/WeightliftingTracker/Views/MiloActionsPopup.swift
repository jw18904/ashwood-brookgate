import SwiftUI

/// A ⋯ menu in Milo's style: a white card over the blurred screen with a title and a stack of big
/// buttons, then Close. Tapping outside closes it too. Present it with `.fullScreenCover` and
/// `.presentationBackground(.ultraThinMaterial)`, toggled inside `withoutAnimation { }`.
struct MiloActionsPopup: View {
    struct Action: Identifiable {
        let title: String
        let systemImage: String
        var isDestructive = false
        let perform: () -> Void
        var id: String { title }
    }

    let title: String
    let actions: [Action]
    let onClose: () -> Void

    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.2 : 0)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(spacing: 18) {
                Text(title)
                    .font(.custom(AppFont.main, size: 28, relativeTo: .title))
                    .foregroundStyle(.black)
                    .multilineTextAlignment(.center)

                VStack(spacing: 10) {
                    ForEach(actions) { action in
                        button(action.title, systemImage: action.systemImage,
                               text: action.isDestructive ? .red : .black,
                               fill: action.isDestructive ? Color.red.opacity(0.1) : Color.black.opacity(0.06),
                               perform: action.perform)
                    }
                    button("Close", systemImage: nil, text: .white, fill: .black, perform: onClose)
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
    }

    private func button(_ title: String, systemImage: String?, text: Color, fill: Color,
                        perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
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
