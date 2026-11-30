import SwiftUI

/// The countdown shown at the bottom of the workout while a timed set is running.
struct HoldTimerBar: View {
    @EnvironmentObject private var holdTimer: HoldTimer

    var body: some View {
        if let hold = holdTimer.current {
            VStack(spacing: 10) {
                let cardio = CardioLibrary.isCardio(hold.exerciseName)
                Text(cardio ? "\(hold.exerciseName) · target \(SetFormat.seconds(hold.seconds))"
                     : "\(hold.exerciseName) · Set \(hold.setNumber)")
                    .appFont(.subheadline)
                // Holds count down; cardio counts up towards the target (the bell rings when you reach it).
                Text(timerInterval: cardio ? hold.startDate...hold.endDate : Date()...max(hold.endDate, Date()),
                     countsDown: !cardio)
                    .font(.custom(AppFont.main, size: 56, relativeTo: .largeTitle))
                    .monospacedDigit()
                    .foregroundStyle(Theme.mainText)
                if cardio {
                    ProgressView(timerInterval: hold.startDate...hold.endDate, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .tint(.white)
                }
                HStack(spacing: 12) {
                    Button {
                        holdTimer.cancel()
                    } label: {
                        Text("Cancel")
                            .font(.appFont(.headline))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .overlay(Capsule().stroke(.white, lineWidth: 1.5))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Abandons this set without logging it")

                    Button {
                        holdTimer.stopEarly()
                    } label: {
                        Text(cardio ? "Finish & log" : "Stop & log")
                            .font(.appFont(.headline))
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .buttonStyle(SolidWhiteButtonStyle())
                    .accessibilityHint("Ends the set now and logs the time held")
                }
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(Theme.background)
        }
    }
}
