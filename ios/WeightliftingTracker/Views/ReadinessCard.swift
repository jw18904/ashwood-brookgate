import SwiftUI

/// Home screen: how recovered each muscle group is (the same 4-day model as "Traditional Splits"),
/// as a ring per group straight on the orange. A ready group is a solid white circle with a tick;
/// one still recovering is a ring that fills as it recovers, with the time left in the middle.
/// The heading names the groups that are ready. Tapping it starts "Traditional Splits".
struct ReadinessCard: View {
    @EnvironmentObject private var store: WorkoutLogStore

    /// Big groups first, then the smaller ones.
    private static let order: [MuscleGroup] = [.legs, .back, .chest, .shoulders, .biceps, .triceps, .abs]

    var body: some View {
        let groups = Readiness.byGroup(store: store)
        VStack(alignment: .leading, spacing: 16) {
            Text(Self.heading(groups))
                .font(.custom(AppFont.main, size: 24, relativeTo: .title2))
                .foregroundStyle(Theme.mainText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 14) {
                HStack(spacing: 18) {
                    ForEach(Self.order.prefix(4), id: \.self) { ring($0, readiness: groups[$0] ?? 1) }
                }
                HStack(spacing: 18) {
                    ForEach(Self.order.suffix(3), id: \.self) { ring($0, readiness: groups[$0] ?? 1) }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func ring(_ group: MuscleGroup, readiness: Double) -> some View {
        let ready = Self.isReady(readiness)
        return VStack(spacing: 6) {
            ZStack {
                if ready {
                    Circle().fill(.white)
                    Image(systemName: "checkmark")
                        .font(.system(size: 22, weight: .heavy))
                        .foregroundStyle(.black)
                } else {
                    Circle().stroke(.black.opacity(0.15), lineWidth: 7)
                    Circle().trim(from: 0, to: max(0.02, readiness))
                        .stroke(.white, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text(Self.timeLeft(readiness))
                        .font(.custom(AppFont.main, size: 15, relativeTo: .subheadline))
                        .foregroundStyle(Theme.mainText)
                        .monospacedDigit()
                }
            }
            .frame(width: 62, height: 62)
            Text(group.title)
                .font(.custom(AppFont.main, size: 12, relativeTo: .caption))
                .foregroundStyle(ready ? Theme.mainText : .black)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(width: 70)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ready ? "\(group.title), ready" : "\(group.title), ready in \(Self.timeLeftSpoken(readiness))")
    }

    static func isReady(_ readiness: Double) -> Bool { readiness >= 0.999 }

    /// "Back, Biceps & Abs are ready to work", or what to say when it's all or none.
    static func heading(_ groups: [MuscleGroup: Double]) -> String {
        let ready = order.filter { isReady(groups[$0] ?? 1) }.map(\.title)
        switch ready.count {
        case 0: return "Everything's still recovering"
        case order.count: return "Everything's ready to work"
        case 1: return "\(ready[0]) is ready to work"
        default: return ready.dropLast().joined(separator: ", ") + " & " + ready.last! + " are ready to work"
        }
    }

    /// Hours of the 4-day recovery still to go: "5h" under a day, otherwise "2d".
    static func timeLeft(_ readiness: Double) -> String {
        let hours = (1 - readiness) * Readiness.recoveryHours
        return hours < 24 ? "\(max(1, Int(hours.rounded())))h" : "\(Int((hours / 24).rounded()))d"
    }

    private static func timeLeftSpoken(_ readiness: Double) -> String {
        let hours = (1 - readiness) * Readiness.recoveryHours
        if hours < 24 {
            let h = max(1, Int(hours.rounded()))
            return h == 1 ? "1 hour" : "\(h) hours"
        }
        let d = Int((hours / 24).rounded())
        return d == 1 ? "1 day" : "\(d) days"
    }
}
