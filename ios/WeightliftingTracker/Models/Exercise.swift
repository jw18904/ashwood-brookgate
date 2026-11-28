import Foundation

struct Exercise: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let reps: Int
    let weightKg: Double?

    init(name: String, reps: Int, weightKg: Double? = nil) {
        self.name = name
        self.reps = reps
        self.weightKg = weightKg
    }

    var displayText: String {
        if let weightKg, weightKg > 0 {
            return "\(reps) \(name) at \(Exercise.formatKg(weightKg))"
        }
        return "\(reps) \(name)"
    }

    /// "40kg", "22.5kg".
    static func formatKg(_ kg: Double) -> String {
        kg.formatted(.number.precision(.fractionLength(0...2))) + "kg"
    }
}
