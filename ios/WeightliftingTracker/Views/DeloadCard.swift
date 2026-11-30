import SwiftUI

/// Home screen: suggests a lighter week after a long block of training or when lifts stall.
struct DeloadCard: View {
    let reason: String
    let onStart: () -> Void
    let onSnooze: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Time for a lighter week?", systemImage: "leaf.fill")
                .appFont(.headline)
            Text(reason)
                .appFont(.subheadline)
            Text("For 7 days, suggestions drop a set and use about 85% of your usual weight.")
                .appFont(.footnote)
            HStack(spacing: 10) {
                Button(action: onSnooze) {
                    Text("Not now")
                        .font(.appFont(.headline))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .overlay(Capsule().stroke(.white.opacity(0.7), lineWidth: 1.5))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                Button(action: onStart) {
                    Text("Start it")
                        .font(.appFont(.headline))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(SolidWhiteButtonStyle())
            }
            .padding(.top, 4)
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(.white.opacity(0.6)))
    }
}

/// Home screen, during a lighter week.
struct LighterWeekBanner: View {
    let until: Date
    let onEnd: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "leaf.fill")
                .foregroundStyle(.black)
            VStack(alignment: .leading, spacing: 1) {
                Text("Lighter week")
                    .appFont(.headline)
                Text("Until \(until.formatted(.dateTime.weekday(.wide).day().month()))")
                    .appFont(.footnote)
            }
            Spacer()
            Button("End now", action: onEnd)
                .font(.appFont(.subheadline))
                .foregroundStyle(.black)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.panel))
    }
}
