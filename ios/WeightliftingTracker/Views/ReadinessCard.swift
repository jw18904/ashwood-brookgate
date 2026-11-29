import SwiftUI

/// Home screen: how recovered each muscle group is (the same 4-day model as "Give me a workout").
/// The body map shades each muscle from white (ready) to dark (just trained), with a bar and
/// percentage per group beside it. Tapping it starts "Give me a workout".
struct ReadinessCard: View {
    @EnvironmentObject private var store: WorkoutLogStore

    var body: some View {
        let groups = Readiness.byGroup(store: store)
        let ready = MuscleGroup.allCases.filter { (groups[$0] ?? 1) >= 0.999 }.count

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Muscle readiness")
                    .appFont(.title3)
                Spacer()
                Text(ready == MuscleGroup.allCases.count ? "All fresh" : "\(ready) of \(MuscleGroup.allCases.count) fully ready")
                    .appFont(.subheadline)
            }

            HStack(alignment: .center, spacing: 16) {
                MuscleMapView(highlight: { _ in .none }, fill: { muscle in
                    guard let group = muscle.group else { return MuscleMapStyle.muscle }
                    return Self.color(for: groups[group] ?? 1)
                })
                .frame(width: 150)
                .accessibilityHidden(true)

                VStack(spacing: 9) {
                    ForEach(MuscleGroup.allCases) { group in
                        let value = groups[group] ?? 1
                        VStack(spacing: 3) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(group.title)
                                    .font(.custom(AppFont.main, size: 14, relativeTo: .footnote))
                                    .foregroundStyle(Theme.mainText)
                                Spacer()
                                Text(Readiness.percent(value))
                                    .font(.custom(AppFont.small, size: 15, relativeTo: .footnote))
                                    .foregroundStyle(Theme.smallText)
                                    .monospacedDigit()
                            }
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.black.opacity(0.15))
                                    Capsule()
                                        .fill(Self.color(for: value))
                                        .frame(width: max(6, geo.size.width * value))
                                }
                            }
                            .frame(height: 6)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(group.title), \(Readiness.percent(value)) ready")
                    }
                }
            }

            HStack(spacing: 8) {
                Text("Just trained")
                LinearGradient(colors: [Self.color(for: 0), Self.color(for: 0.5), Self.color(for: 1)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(height: 6)
                    .clipShape(Capsule())
                Text("Ready")
            }
            .font(.custom(AppFont.small, size: 14, relativeTo: .caption))
            .foregroundStyle(Theme.smallText)
            .accessibilityHidden(true)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.panel))
    }

    /// White when fully recovered, darkening toward near-black for a muscle trained just now.
    static func color(for readiness: Double) -> Color {
        Color.white.mix(with: .black, by: (1 - max(0, min(1, readiness))) * 0.85)
    }
}
