import SwiftUI

/// "How did that feel?": 1 (easy) to 5 (max), shown on an exercise once its sets are done.
/// The colours run from white through cream and rust to black as the effort rises.
struct FeelPicker: View {
    let onPick: (Int) -> Void

    @State private var picked: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("How did that feel?")
                    .font(.custom(AppFont.main, size: 15, relativeTo: .subheadline))
                    .foregroundStyle(Theme.mainText)
                Spacer()
                Text(picked.map { Feel.repsLeft($0) } ?? "1 easy · 5 max")
                    .font(.custom(AppFont.small, size: 15, relativeTo: .footnote))
                    .foregroundStyle(Theme.smallText)
                    .contentTransition(.opacity)
            }
            HStack(spacing: 7) {
                ForEach(Feel.range, id: \.self) { value in
                    Button {
                        withAnimation(.snappy) { picked = value }
                        Task {
                            try? await Task.sleep(for: .milliseconds(450))
                            onPick(value)
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Text("\(value)")
                                .font(.custom(AppFont.main, size: 18, relativeTo: .body))
                                .foregroundStyle(Self.textColor(value))
                                .frame(maxWidth: .infinity)
                                .frame(height: 40)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Self.color(value)))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(.white, lineWidth: picked == value ? 3 : 0))
                                .scaleEffect(picked == value ? 1.08 : 1)
                            Text(Feel.label(value))
                                .font(.custom(AppFont.small, size: 13, relativeTo: .caption2))
                                .foregroundStyle(Theme.smallText.opacity(0.8))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    .buttonStyle(PopupButtonStyle())
                    .disabled(picked != nil)
                    .accessibilityLabel("\(value), \(Feel.label(value)), \(Feel.repsLeft(value))")
                }
            }
        }
        .sensoryFeedback(.selection, trigger: picked)
    }

    /// White → cream → rust → deep brown → black.
    static func color(_ value: Int) -> Color {
        switch value {
        case 1: return .white
        case 2: return Color(red: 1.0, green: 0.89, blue: 0.77)
        case 3: return Color(red: 0.71, green: 0.28, blue: 0.11)
        case 4: return Color(red: 0.36, green: 0.13, blue: 0.05)
        default: return .black
        }
    }

    static func textColor(_ value: Int) -> Color { value <= 2 ? .black : .white }
}

/// The icon and plain-English reason behind a suggested weight or rep target.
struct AdviceLine: View {
    let suggestion: Suggestion

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: suggestion.symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.black)
                .padding(.top, 1)
            Text(suggestion.reason)
                .appFont(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Slides up as soon as an exercise's last set is logged: "How did Bench Press feel?" 1–5.
struct FeelPrompt: View {
    let exerciseName: String
    let onPick: (Int) -> Void
    let onSkip: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(exerciseName)
                    .font(.custom(AppFont.main, size: 17, relativeTo: .headline))
                    .foregroundStyle(Theme.mainText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer()
                Button("Skip", action: onSkip)
                    .font(.custom(AppFont.small, size: 17, relativeTo: .subheadline))
                    .foregroundStyle(Theme.smallText)
            }
            FeelPicker(onPick: onPick)
                .id(exerciseName)
        }
        .padding(16)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26, style: .continuous)
                .fill(Theme.background)
                .shadow(color: .black.opacity(0.18), radius: 14, y: -4)
        )
        .overlay(alignment: .top) {
            Capsule().fill(.white.opacity(0.6)).frame(width: 36, height: 4).padding(.top, 6)
        }
    }
}
