import Charts
import SwiftUI

/// History's strength sections: a prompt for bodyweight (if it's missing), a score per muscle
/// group, and an estimated one-rep-max trend for each lift.
struct StrengthSections: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @AppStorage(Strength.bodyweightKey) private var bodyweightKg = 0.0
    @State private var lift: String?
    @State private var typing = false
    @State private var typed = ""

    var body: some View {
        let lifts = Strength.trackedLifts(store: store)
        let scores = Strength.groupScores(store: store)
        let indices = Strength.groupIndices(store: store)
        if lifts.isEmpty && scores.isEmpty {
            Section {
                Text("Log a weighted exercise on two different days to see your strength here.")
                    .appFont(.subheadline)
            } header: {
                Text("Strength")
            }
            .listRowBackground(Theme.panel)
            // The index charts show from the start, empty, saying how many more days each needs.
            indexSection(indices)
                .listRowBackground(Theme.panel)
        } else {
            if bodyweightKg <= 0 {
                bodyweightPrompt
                    .listRowBackground(Theme.panel)
            }
            if !scores.isEmpty {
                scoresSection(scores)
                    .listRowBackground(Theme.panel)
            }
            indexSection(indices)
                .listRowBackground(Theme.panel)
            if !lifts.isEmpty {
                trendSection(lifts)
                    .listRowBackground(Theme.panel)
            }
        }
    }

    // MARK: - Bodyweight

    private var bodyweightPrompt: some View {
        Section {
            Button {
                MiloKeypad.open {
                    typed = ""
                    typing = true
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "scalemass.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(.white))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Add your bodyweight")
                            .font(.appFont(.headline))
                            .foregroundStyle(Theme.mainText)
                        Text("To get relative strength data, input your bodyweight.")
                            .appFont(.caption)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.white)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .miloKeypad(isPresented: $typing, title: "Bodyweight", hint: "0", unit: WeightUnit.current.symbol,
                        allowsDecimal: true, maxLength: 5, typed: $typed) {
                if let kg = SetFormat.parseKg(typed) { Strength.setBodyweight(kg) }
                typed = ""
            }
        }
    }

    /// "1.20× BW" with a bodyweight, otherwise a plain score.
    private func relative(_ kg: Double) -> String {
        bodyweightKg > 0 ? (kg / bodyweightKg).formatted(.number.precision(.fractionLength(2))) + "× BW"
            : "\(Int(WeightUnit.current.fromKg(kg).rounded()))"
    }

    // MARK: - By muscle group

    private func scoresSection(_ scores: [Strength.GroupScore]) -> some View {
        let top = scores.map(\.kg).max() ?? 1
        return Section {
            ForEach(scores) { score in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(score.group.title)
                            .font(.appFont(.headline))
                            .foregroundStyle(Theme.mainText)
                        Spacer(minLength: 8)
                        if let change = score.change {
                            changeLabel(change)
                        }
                        Text(relative(score.kg))
                            .font(.custom(AppFont.main, size: 20, relativeTo: .title3))
                            .foregroundStyle(Theme.mainText)
                            .monospacedDigit()
                    }
                    GeometryReader { geometry in
                        Capsule()
                            .fill(.white.opacity(0.2))
                            .overlay(alignment: .leading) {
                                Capsule()
                                    .fill(.white)
                                    .frame(width: max(8, geometry.size.width * score.kg / top))
                            }
                    }
                    .frame(height: 8)
                    Text("From your \(score.lift)")
                        .appFont(.caption)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Strength by muscle group")
        } footer: {
            Text("Each score is your strongest lift for that muscle group in the last 8 weeks: its estimated one-rep max, converted to a barbell equivalent so dumbbell, cable and machine lifts count too"
                 + (bodyweightKg > 0 ? ", divided by your bodyweight." : ".")
                 + " The arrow compares with the 8 weeks before.")
                .appFont(.footnote)
        }
    }

    private func changeLabel(_ change: Double) -> some View {
        let percent = Int((change * 100).rounded())
        return HStack(spacing: 2) {
            Image(systemName: percent >= 0 ? "arrow.up" : "arrow.down")
                .font(.system(size: 11, weight: .heavy))
            Text("\(abs(percent))%")
                .font(.custom(AppFont.small, size: 17, relativeTo: .subheadline))
        }
        .foregroundStyle(.black)
    }

    // MARK: - Index per muscle group

    /// Every muscle group, always: its index chart once it's been trained with weights on two
    /// days, otherwise the same empty axes saying how many more days it needs.
    private func indexSection(_ indices: [Strength.GroupIndex]) -> some View {
        // Every chart runs from the first workout logged, so they line up.
        let first = store.logs.map(\.date).min().map { Calendar.current.startOfDay(for: $0) }
        let start = min(first ?? .now, Date.now.addingTimeInterval(-28 * 86_400))
        let byGroup = Dictionary(uniqueKeysWithValues: indices.map { ($0.group, $0) })
        return Section {
            ForEach(MuscleGroup.allCases) { group in
                let points = byGroup[group]?.points ?? []
                if points.count >= 2 {
                    indexRow(group, points: points, from: start)
                } else {
                    emptyIndexRow(group, daysLogged: points.count, from: start)
                }
            }
        } header: {
            Text(bodyweightKg > 0 ? "Relative strength index" : "Strength index")
        } footer: {
            Text("100 is where you started. Each muscle group moves with the change in its lifts' estimated one-rep max"
                 + (bodyweightKg > 0 ? " relative to your bodyweight" : "")
                 + " from one session to the next, so adding new exercises doesn't move it. Legs weigh quads 30%, glutes and hamstrings 25% each, calves 10%, inner and outer thighs 5% each; back weighs lats 60%, traps and lower back 20% each.")
                .appFont(.footnote)
        }
    }

    private func indexRow(_ group: MuscleGroup, points: [Strength.IndexPoint], from start: Date) -> some View {
        let latest = points.last?.value ?? 100
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(group.title)
                    .font(.appFont(.headline))
                    .foregroundStyle(Theme.mainText)
                Spacer(minLength: 8)
                changeLabel((latest - 100) / 100)
                Text("\(Int(latest.rounded()))")
                    .font(.custom(AppFont.main, size: 20, relativeTo: .title3))
                    .foregroundStyle(Theme.mainText)
                    .monospacedDigit()
            }
            indexChart(points, from: start)
                .frame(height: 96)
            if let first = points.first {
                Text("Since " + first.day.formatted(.dateTime.day().month(.abbreviated).year()))
                    .appFont(.caption)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    /// No chart yet: the axes and the line at 100, and how many more days of training it needs.
    private func emptyIndexRow(_ group: MuscleGroup, daysLogged: Int, from start: Date) -> some View {
        let more = max(1, 2 - daysLogged)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(group.title)
                    .font(.appFont(.headline))
                    .foregroundStyle(Theme.mainText)
                Spacer(minLength: 8)
                Text("–")
                    .font(.custom(AppFont.main, size: 20, relativeTo: .title3))
                    .foregroundStyle(Theme.mainText.opacity(0.6))
            }
            indexChart([], from: start)
                .frame(height: 96)
                .overlay {
                    Text("Log a weighted \(group.title.lowercased()) exercise on \(more) more \(more == 1 ? "day" : "days") to start this chart")
                        .font(.custom(AppFont.small, size: 16, relativeTo: .footnote))
                        .foregroundStyle(.black)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.background))
                        .padding(.horizontal, 24)
                        .padding(.trailing, 24)
                }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private func indexChart(_ points: [Strength.IndexPoint], from start: Date) -> some View {
        let end = max(Date.now, points.last?.day ?? .now)
        return Chart {
            RuleMark(y: .value("Start", 100))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .foregroundStyle(.white.opacity(0.7))
            ForEach(points) { point in
                LineMark(x: .value("Date", point.day, unit: .day), y: .value("Index", point.value))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(.black)
                PointMark(x: .value("Date", point.day, unit: .day), y: .value("Index", point.value))
                    .symbolSize(18)
                    .foregroundStyle(.black)
            }
        }
        .chartYScale(domain: points.isEmpty ? 95...105 : yRange(points))
        .chartXScale(domain: start...end)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated), centered: false)
                    .font(.custom(AppFont.small, size: 13))
                    .foregroundStyle(Theme.smallText)
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine()
                AxisValueLabel()
                    .font(.custom(AppFont.small, size: 13))
                    .foregroundStyle(Theme.smallText)
            }
        }
    }

    /// The index's range with a little room above and below, always including 100.
    private func yRange(_ points: [Strength.IndexPoint]) -> ClosedRange<Double> {
        let values = points.map(\.value) + [100]
        let low = values.min() ?? 100, high = values.max() ?? 100
        let pad = max(1, (high - low) * 0.15)
        return (low - pad)...(high + pad)
    }

    // MARK: - Per lift

    private func trendSection(_ lifts: [String]) -> some View {
        let shown = lift.flatMap { lifts.contains($0) ? $0 : nil } ?? lifts[0]
        let points = Strength.trend(for: shown, store: store)
        return Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(lifts, id: \.self) { name in
                        let isOn = name == shown
                        Button {
                            withAnimation(.snappy) { lift = name }
                        } label: {
                            Text(name)
                                .font(.custom(AppFont.main, size: 14, relativeTo: .subheadline))
                                .foregroundStyle(isOn ? .white : .black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(isOn ? Color.black : Color.white.opacity(0.45)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                    }
                }
            }
            chart(points)
                .frame(height: 220)
                .padding(.vertical, 8)
            summary(points)
        } header: {
            Text("Strength trend")
        } footer: {
            Text("Estimated one-rep max: the most you could likely lift once, from your best set each day (Epley formula), counting the reps you had left from your \u{201C}how did that feel\u{201D} rating. Sets of more than 12 reps only count when there's nothing lower.")
                .appFont(.footnote)
        }
    }

    @ViewBuilder
    private func summary(_ points: [Strength.Point]) -> some View {
        if let first = points.first, let last = points.last {
            let change = (last.kg - first.kg) / first.kg
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Now")
                        .appFont(.subheadline)
                    Spacer()
                    Text(SetFormat.kg(last.kg))
                        .font(.custom(AppFont.main, size: 20, relativeTo: .title3))
                        .foregroundStyle(Theme.mainText)
                    if bodyweightKg > 0 {
                        Text("· " + relative(last.kg))
                            .font(.custom(AppFont.small, size: 18, relativeTo: .body))
                            .foregroundStyle(.black)
                    }
                }
                Text((change >= 0 ? "Up " : "Down ") + "\(abs(Int((change * 100).rounded())))% since "
                     + first.day.formatted(.dateTime.day().month(.abbreviated)))
                    .appFont(.caption)
            }
        }
    }

    private func chart(_ points: [Strength.Point]) -> some View {
        let unit = WeightUnit.current
        let day: TimeInterval = 86_400
        let first = points.first?.day ?? .now
        let last = points.last?.day ?? .now
        let pad = last.timeIntervalSince(first) < 6 * day ? 3.5 * day : 0.5 * day
        let domain = first.addingTimeInterval(-pad + day / 2)...last.addingTimeInterval(pad + day / 2)
        return Chart(points) { point in
            LineMark(x: .value("Date", point.day, unit: .day), y: .value("e1RM", unit.fromKg(point.kg)))
                .interpolationMethod(.monotone)
            PointMark(x: .value("Date", point.day, unit: .day), y: .value("e1RM", unit.fromKg(point.kg)))
        }
        .foregroundStyle(.black)
        .chartYAxisLabel(unit.symbol)
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXScale(domain: domain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.day().month(.abbreviated), centered: false)
                    .font(.custom(AppFont.small, size: 14))
                    .foregroundStyle(Theme.smallText)
            }
        }
        .chartYAxis {
            AxisMarks { _ in
                AxisGridLine()
                AxisValueLabel()
                    .font(.custom(AppFont.small, size: 14))
                    .foregroundStyle(Theme.smallText)
            }
        }
    }
}
