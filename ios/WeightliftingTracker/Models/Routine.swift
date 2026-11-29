import Foundation
import SwiftData

/// A saved workout the user can start again with one tap.
@Model
final class Routine {
    var name: String = ""
    /// True for the built-in Push, Pull and Legs routines.
    var isPushPullLegs: Bool = false
    var sortOrder: Int = 0
    var createdAt: Date = Date()
    var items: [PlanItem] = []

    init(name: String, items: [PlanItem], isPushPullLegs: Bool = false, sortOrder: Int = 0) {
        self.name = name
        self.items = items
        self.isPushPullLegs = isPushPullLegs
        self.sortOrder = sortOrder
        self.createdAt = Date()
    }

    var exerciseSummary: String {
        items.map(\.exerciseName).joined(separator: " · ")
    }
}
