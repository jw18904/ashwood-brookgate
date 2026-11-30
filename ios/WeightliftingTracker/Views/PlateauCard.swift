import SwiftUI

/// Home screen: lifts that have stalled, or look about to, with an idea for each.
struct PlateauCard: View {
    let alerts: [PlateauAlert]
    let onOpen: (String) -> Void
    let onDismiss: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "chart.line.flattrend.xyaxis")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.black)
                Text(alerts.count == 1 ? "Heads up: a lift has stalled" : "Heads up: some lifts have stalled")
                    .appFont(.headline)
            }

            ForEach(alerts) { alert in
                VStack(alignment: .leading, spacing: 8) {
                    Text(alert.message)
                        .font(.custom(AppFont.main, size: 16, relativeTo: .subheadline))
                        .foregroundStyle(Theme.mainText)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "lightbulb.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.black)
                            .padding(.top, 2)
                        Text(alert.idea)
                            .appFont(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: 10) {
                        Button("See progress") { onOpen(alert.exerciseName) }
                            .font(.custom(AppFont.main, size: 15, relativeTo: .subheadline))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(.white))
                        Button("Got it") { onDismiss(alert.exerciseName) }
                            .font(.custom(AppFont.main, size: 15, relativeTo: .subheadline))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .overlay(Capsule().stroke(.white.opacity(0.7), lineWidth: 1.5))
                            .accessibilityHint("Hides this for two weeks")
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
                if alert.id != alerts.last?.id {
                    Divider().overlay(Color.black.opacity(0.12))
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
    }
}
