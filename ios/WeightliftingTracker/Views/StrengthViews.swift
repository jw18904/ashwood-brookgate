import Charts
import SwiftUI

/// History's strength sections: a prompt for bodyweight (if it's missing), a score per muscle
/// group, and an estimated one-rep-max trend for each lift.
struct StrengthSections: View {
    @EnvironmentObject private var store: WorkoutLogStore
    @AppStorage(Strength.bodyweightKey) private var bodyweightKg = 0.0
    @State private var lift: String?
    /// The muscle group picked on the strength map.
    @State private var mapGroup: MuscleGroup?
    @State private var typing = false
    @State private var typed = ""

    var body: some View {
        let lifts = Strength.trackedLifts(store: store)
        let scores = Strength.groupScores(store: store)
        let indices = Strength.groupIndices(store: store).filter { $0.points.count >= 2 }
        if lifts.isEmpty && scores.isEmpty {
            Section {
                Text("Log a weighted exercise on two different days to see your strength here.")
                    .appFont(.subheadline)
            } header: {
                Text("Strength")
            }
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
            if !indices.isEmpty {
                indexSection(indices)
                    .listRowBackground(Theme.panel)
            }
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
        Section {
            StrengthMap(scores: scores, bodyweightKg: bodyweightKg, selection: $mapGroup)
                .padding(.vertical, 6)
        } header: {
            Text("Strength by muscle group")
        } footer: {
            Text("Milo's muscles are coloured by how much stronger you've got in the last 8 weeks against the 8 before. Tap one for its score: your strongest recent lift for it as an estimated one-rep max, converted to a barbell equivalent so dumbbell, cable and machine lifts count too"
                 + (bodyweightKg > 0 ? ", divided by your bodyweight." : "."))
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

    private func indexSection(_ indices: [Strength.GroupIndex]) -> some View {
        // Every chart runs from the first workout logged, so they line up.
        let start = store.logs.map(\.date).min().map { Calendar.current.startOfDay(for: $0) } ?? .now
        return Section {
            ForEach(indices) { index in
                let latest = index.points.last?.value ?? 100
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(index.group.title)
                            .font(.appFont(.headline))
                            .foregroundStyle(Theme.mainText)
                        Spacer(minLength: 8)
                        changeLabel((latest - 100) / 100)
                        Text("\(Int(latest.rounded()))")
                            .font(.custom(AppFont.main, size: 20, relativeTo: .title3))
                            .foregroundStyle(Theme.mainText)
                            .monospacedDigit()
                    }
                    indexChart(index.points, from: start)
                        .frame(height: 96)
                    if let first = index.points.first {
                        Text("Since " + first.day.formatted(.dateTime.day().month(.abbreviated).year()))
                            .appFont(.caption)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text(bodyweightKg > 0 ? "Relative strength index" : "Strength index")
        } footer: {
            Text("100 is where you started. Each muscle group moves with the change in its lifts' estimated one-rep max"
                 + (bodyweightKg > 0 ? " relative to your bodyweight" : "")
                 + " from one session to the next, so adding new exercises doesn't move it. Legs weigh quads 30%, glutes and hamstrings 25% each, calves and inner thighs 10% each; back weighs lats 60%, traps and lower back 20% each.")
                .appFont(.footnote)
        }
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
        .chartYScale(domain: .automatic(includesZero: false))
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

/// Milo, front and back, with each muscle group coloured by how much stronger it's got lately:
/// grey slipping, light red holding, deeper reds climbing. Tap a muscle (or a name) to see its
/// score; the chosen group is outlined in white.
struct StrengthMap: View {
    let scores: [Strength.GroupScore]
    let bodyweightKg: Double
    @Binding var selection: MuscleGroup?

    /// The colour for a group's change over 8 weeks (nil: nothing to compare with yet).
    static func progressColor(_ change: Double?) -> Color {
        let holding = Color(red: 0.99, green: 0.80, blue: 0.78)
        guard let change else { return holding }
        if change <= -0.02 { return Color(white: 0.82) }
        if change < 0.02 { return holding }
        if change < 0.06 { return MiloMuscleMap.secondaryColor }
        return MiloMuscleMap.primaryColor
    }

    private var byGroup: [MuscleGroup: Strength.GroupScore] {
        Dictionary(uniqueKeysWithValues: scores.map { ($0.group, $0) })
    }

    /// The picked group, else the one that's climbed most.
    private var selected: Strength.GroupScore? {
        selection.flatMap { byGroup[$0] } ?? scores.max { ($0.change ?? -1) < ($1.change ?? -1) }
    }

    private func relative(_ kg: Double) -> String {
        bodyweightKg > 0 ? (kg / bodyweightKg).formatted(.number.precision(.fractionLength(2))) + "× BW"
            : "\(Int(WeightUnit.current.fromKg(kg).rounded()))"
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 18) {
                figure(.front, title: "Front")
                figure(.back, title: "Back")
            }
            .frame(maxWidth: 320)
            .frame(maxWidth: .infinity)

            legend

            FlowLayout(spacing: 8) {
                ForEach(scores) { score in
                    chip(score)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let selected {
                card(selected)
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func figure(_ side: MiloFigure.Side, title: String) -> some View {
        let groups = byGroup
        let chosen = selected?.group
        return VStack(spacing: 6) {
            MiloFigure(side: side,
                       onTap: { muscle in
                           guard let group = muscle.group, groups[group] != nil else { return }
                           withAnimation(.snappy) { selection = group }
                       },
                       fill: { muscle in muscle.group.flatMap { groups[$0] }.map { Self.progressColor($0.change) } },
                       outline: { muscle in muscle.group != nil && muscle.group == chosen })
            Text(title)
                .appFont(.caption)
        }
        .frame(maxWidth: .infinity)
    }

    private var legend: some View {
        HStack(spacing: 12) {
            ForEach([(-0.05, "Slipping"), (0.0, "Holding"), (0.04, "Up"), (0.1, "Up 6%+")], id: \.1) { change, label in
                HStack(spacing: 5) {
                    Circle()
                        .fill(Self.progressColor(change))
                        .frame(width: 10, height: 10)
                    Text(label)
                        .font(.custom(AppFont.small, size: 15, relativeTo: .caption))
                        .foregroundStyle(.black)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func chip(_ score: Strength.GroupScore) -> some View {
        let isOn = score.group == selected?.group
        return Button {
            withAnimation(.snappy) { selection = score.group }
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(Self.progressColor(score.change))
                    .frame(width: 9, height: 9)
                Text(score.group.title)
                Text(relative(score.kg))
                    .opacity(0.75)
            }
            .font(.custom(AppFont.main, size: 13, relativeTo: .caption))
            .foregroundStyle(isOn ? .white : .black)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(isOn ? Color.black : Color.white.opacity(0.45)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func card(_ score: Strength.GroupScore) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(score.group.title)
                    .font(.custom(AppFont.main, size: 24, relativeTo: .title2))
                    .foregroundStyle(Theme.mainText)
                Spacer(minLength: 8)
                Text(relative(score.kg))
                    .font(.custom(AppFont.main, size: 24, relativeTo: .title2))
                    .foregroundStyle(Theme.mainText)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let change = score.change {
                    let percent = Int((change * 100).rounded())
                    Image(systemName: percent >= 0 ? "arrow.up" : "arrow.down")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(.black)
                    Text("\(abs(percent))% in 8 weeks")
                        .appFont(.subheadline)
                } else {
                    Text("New: the change shows after 8 weeks")
                        .appFont(.subheadline)
                }
                Spacer(minLength: 8)
                Text("From your \(score.lift)")
                    .appFont(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.black.opacity(0.12)))
        .accessibilityElement(children: .combine)
    }
}
