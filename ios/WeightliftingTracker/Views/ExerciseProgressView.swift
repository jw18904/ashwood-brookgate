import Charts
import SwiftUI

/// Navigation value for an exercise's progress screen (used in the Exercises tab).
struct ExerciseProgressRoute: Hashable {
    let exerciseName: String
}

/// An exercise's landing page when it's in the library; otherwise (older entries with
/// names outside the library) just its records, chart and history.
struct ExerciseProgressView: View {
    let exerciseName: String
    /// Put the progress chart at the top of the page.
    var chartFirst = true

    var body: some View {
        if let exercise = ExerciseLibrary.exercise(named: exerciseName) {
            ExerciseDetailView(exercise: exercise, chartFirst: chartFirst)
        } else {
            List {
                Group {
                    ExerciseHistorySections(exerciseName: exerciseName, chartFirst: chartFirst)
                }
                .listRowBackground(Theme.panel)
            }
            .themedList()
            .navigationTitle(exerciseName)
        }
    }
}

/// Personal records, a progress chart and every session's sets for one exercise, as List sections.
struct ExerciseHistorySections: View {
    @EnvironmentObject private var store: WorkoutLogStore

    let exerciseName: String
    /// Show the progress chart before the personal records.
    var chartFirst = false

    private var isTimed: Bool { ExerciseLibrary.exercise(named: exerciseName)?.isTimed ?? false }
    private var timedRecordTitle: String { CardioLibrary.isCardio(exerciseName) ? "Longest session" : "Longest hold" }

    enum Metric: String, CaseIterable, Identifiable {
        case topWeight = "Top weight"
        case oneRepMax = "Est. 1-rep max"
        case reps = "Best reps"
        var id: String { rawValue }
    }

    @State private var metric: Metric?

    var body: some View {
        let points = store.progressPoints(for: exerciseName)
        let records = store.records(for: exerciseName)
        let hasWeight = points.contains { $0.topWeight != nil }
        let shownMetric = metric ?? (hasWeight ? .topWeight : .reps)

        if points.isEmpty {
            Section("Your history") {
                Text("No sets logged yet. Log this exercise in a workout and your records, chart and history will appear here.")
                    .appFont(.subheadline)
            }
        } else {
            if chartFirst {
                chartSection(points: points, hasWeight: hasWeight, shownMetric: shownMetric)
                recordsSection(records)
            } else {
                recordsSection(records)
                chartSection(points: points, hasWeight: hasWeight, shownMetric: shownMetric)
            }

            Section("History") {
                ForEach(points.reversed()) { point in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(point.day.formatted(.dateTime.weekday(.abbreviated).day().month().year()))
                        Text(point.summary)
                            .appFont(.caption)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func recordsSection(_ records: ExerciseRecords) -> some View {
        Section("Personal records") {
            if let heaviest = records.heaviest, let weight = heaviest.weightKg {
                recordRow("Heaviest weight",
                          value: "\(SetFormat.kg(weight)) × \(heaviest.reps)",
                          date: heaviest.date)
            }
            if let best = records.bestOneRepMax, let e1rm = best.estimatedOneRepMax {
                recordRow("Best est. 1-rep max",
                          value: SetFormat.kg((e1rm * 2).rounded() / 2),
                          date: best.date)
            }
            if let most = records.mostReps {
                recordRow(isTimed ? timedRecordTitle : "Most reps in a set", value: most.setSummary, date: most.date)
            }
            LabeledContent("Sets logged", value: "\(records.totalSets)")
        }
    }

    @ViewBuilder
    private func chartSection(points: [ProgressPoint], hasWeight: Bool, shownMetric: Metric) -> some View {
        Section {
            Picker("Chart", selection: Binding(get: { shownMetric }, set: { metric = $0 })) {
                ForEach(hasWeight ? Metric.allCases : [.reps]) { Text($0 == .reps && isTimed ? timedRecordTitle : $0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            chart(points: points, metric: shownMetric)
                .frame(height: 220)
                .padding(.vertical, 8)
        } header: {
            Text("Progress")
        } footer: {
            if shownMetric == .oneRepMax {
                Text("Estimated from your best set each day (Epley formula): the most you could likely lift for a single rep.")
                    .appFont(.footnote)
            }
        }
    }

    private func recordRow(_ title: String, value: String, date: Date) -> some View {
        LabeledContent {
            VStack(alignment: .trailing, spacing: 2) {
                Text(value)
                Text(date.formatted(.dateTime.day().month().year()))
                    .appFont(.caption)
            }
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.goldGradient)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(.black))
                    .overlay(Circle().stroke(Theme.gold.opacity(0.6), lineWidth: 1))
            }
        }
    }

    private func value(of point: ProgressPoint, for metric: Metric) -> Double? {
        switch metric {
        case .topWeight: return point.topWeight.map(WeightUnit.current.fromKg)
        case .oneRepMax: return point.bestOneRepMax.map(WeightUnit.current.fromKg)
        case .reps: return Double(point.bestReps)
        }
    }

    private func chart(points: [ProgressPoint], metric: Metric) -> some View {
        let data = points.compactMap { point in value(of: point, for: metric).map { (point.day, $0) } }
        // Always show at least a week, centred on the sessions, so the axis is in days (not hours)
        // even when there's only one session.
        let day: TimeInterval = 86_400
        let first = data.map(\.0).min() ?? .now
        let last = data.map(\.0).max() ?? .now
        let pad = last.timeIntervalSince(first) < 6 * day ? 3.5 * day : 0.5 * day
        let domain = first.addingTimeInterval(-pad + day / 2)...last.addingTimeInterval(pad + day / 2)
        return Chart(data, id: \.0) { day, value in
            LineMark(x: .value("Date", day, unit: .day), y: .value(metric.rawValue, value))
                .interpolationMethod(.monotone)
            PointMark(x: .value("Date", day, unit: .day), y: .value(metric.rawValue, value))
        }
        .foregroundStyle(.black)
        .chartYAxisLabel(metric == .reps ? (isTimed ? "sec" : "reps") : WeightUnit.current.symbol)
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

#Preview {
    NavigationStack {
        ExerciseProgressView(exerciseName: "Barbell Bench Press")
            .environmentObject(WorkoutLogStore())
    }
}
