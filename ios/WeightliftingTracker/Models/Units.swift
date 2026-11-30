import Foundation

/// Kilograms or pounds, chosen in Settings. Weights are always stored in kilograms;
/// this only changes how they're shown, typed and stepped.
enum WeightUnit: String, CaseIterable, Identifiable {
    case kg, lb

    static let storageKey = "weightUnit"
    static let kgPerLb = 0.45359237

    /// The unit chosen in Settings (kilograms until changed).
    static var current: WeightUnit {
        WeightUnit(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .kg
    }

    var id: String { rawValue }
    var symbol: String { rawValue }
    var title: String { self == .kg ? "Kilograms" : "Pounds" }

    func fromKg(_ kg: Double) -> Double { self == .kg ? kg : kg / Self.kgPerLb }
    func toKg(_ value: Double) -> Double { self == .kg ? value : value * Self.kgPerLb }

    /// The − / + step on weight fields.
    var step: Double { self == .kg ? 2.5 : 5 }

    /// Decimal places shown: up to 2 for kg (22.25), 1 for lb (88.2).
    var maxFractionDigits: Int { self == .kg ? 2 : 1 }
}
