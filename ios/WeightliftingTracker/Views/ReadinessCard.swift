import SwiftUI

/// Home screen: how recovered each muscle group is (the same 4-day model as "Traditional Splits"),
/// as a compact two-column list of bars shaded from white (ready) to dark (just trained).
/// Tapping it starts "Traditional Splits".
struct ReadinessCard: View {
    @EnvironmentObject private var store: WorkoutLogStore

    private let columns = [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)]

    var body: some View {
        let groups = Readiness.byGroup(store: store)
        let ready = MuscleGroup.allCases.filter { (groups[$0] ?? 1) >= 0.999 }.count

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Muscle readiness")
                    .appFont(.headline)
                Spacer()
                Text(ready == MuscleGroup.allCases.count ? "All fresh" : "\(ready) of \(MuscleGroup.allCases.count) fully ready")
                    .appFont(.subheadline)
            }

            LazyVGrid(columns: columns, alignment: .leading, spacing: 9) {
                ForEach(MuscleGroup.allCases) { group in
                    let value = groups[group] ?? 1
                    HStack(spacing: 8) {
                        Text(group.title)
                            .font(.custom(AppFont.main, size: 13, relativeTo: .footnote))
                            .foregroundStyle(Theme.mainText)
                            .lineLimit(1)
                            .frame(width: 66, alignment: .leading)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.black.opacity(0.15))
                                Capsule()
                                    .fill(Self.color(for: value))
                                    .frame(width: max(5, geo.size.width * value))
                            }
                        }
                        .frame(height: 6)
                        Text(Readiness.percent(value))
                            .font(.custom(AppFont.small, size: 14, relativeTo: .footnote))
                            .foregroundStyle(Theme.smallText)
                            .monospacedDigit()
                            .frame(width: 34, alignment: .trailing)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(group.title), \(Readiness.percent(value)) ready")
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
    }

    /// White when fully recovered, darkening toward near-black for a muscle trained just now.
    static func color(for readiness: Double) -> Color {
        Color.white.mix(with: .black, by: (1 - max(0, min(1, readiness))) * 0.85)
    }
}
