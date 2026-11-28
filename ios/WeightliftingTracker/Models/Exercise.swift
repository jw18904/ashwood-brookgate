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
        if let weightKg {
            return "\(reps) \(name) at \(Int(weightKg))kg"
        }
        return "\(reps) \(name)"
    }
}
