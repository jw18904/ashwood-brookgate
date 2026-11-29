import Charts
import SwiftUI

/// Navigation value for an exercise's progress screen (used in the Exercises tab).
struct ExerciseProgressRoute: Hashable {
    let exerciseName: String
}

/// Personal records, a progress chart and recent history for one exercise.
struct ExerciseProgressView: View {
    @EnvironmentObject private var store: WorkoutLogStore

    let exerciseName: String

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

        List {
            Group {
            if points.isEmpty {
                ContentUnavailableView(
                    "No sets logged yet",
                    systemImage: "chart.line.uptrend.xyaxis",
                    description: Text("Log \(exerciseName) in a workout and your progress will appear here.")
                )
            } else {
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
                        recordRow("Most reps in a set", value: most.setSummary, date: most.date)
                    }
                    LabeledContent("Sets logged", value: "\(records.totalSets)")
                }

                Section {
                    Picker("Chart", selection: Binding(get: { shownMetric }, set: { metric = $0 })) {
                        ForEach(hasWeight ? Metric.allCases : [.reps]) { Text($0.rawValue).tag($0) }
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

                Section("Recent") {
                    ForEach(points.reversed().prefix(10)) { point in
                        LabeledContent(point.day.formatted(.dateTime.day().month().year()), value: point.summary)
                    }
                }
            }
                    }
            .listRowBackground(Theme.panel)
        }
        .themedList()
        .navigationTitle(exerciseName)
    }

    private func recordRow(_ title: String, value: String, date: Date) -> some View {
        LabeledContent {
            VStack(alignment: .trailing, spacing: 2) {
                Text(value)
                Text(date.formatted(.dateTime.day().month().year()))
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
            }
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: "trophy.fill")
                    .foregroundStyle(.orange)
            }
        }
    }

    private func value(of point: ProgressPoint, for metric: Metric) -> Double? {
        switch metric {
        case .topWeight: return point.topWeight
        case .oneRepMax: return point.bestOneRepMax
        case .reps: return Double(point.bestReps)
        }
    }

    private func chart(points: [ProgressPoint], metric: Metric) -> some View {
        let data = points.compactMap { point in value(of: point, for: metric).map { (point.day, $0) } }
        return Chart(data, id: \.0) { day, value in
            LineMark(x: .value("Date", day, unit: .day), y: .value(metric.rawValue, value))
                .interpolationMethod(.monotone)
            PointMark(x: .value("Date", day, unit: .day), y: .value(metric.rawValue, value))
        }
        .foregroundStyle(.red)
        .chartYAxisLabel(metric == .reps ? "reps" : "kg")
        .chartYScale(domain: .automatic(includesZero: false))
    }
}

#Preview {
    NavigationStack {
        ExerciseProgressView(exerciseName: "Barbell Bench Press")
            .environmentObject(WorkoutLogStore())
    }
}
