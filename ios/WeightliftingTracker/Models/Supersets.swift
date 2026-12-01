import Foundation

/// Something in a workout list that can be linked into a superset with its neighbours.
/// Neighbouring items sharing a `supersetID` form one superset of 2–4 exercises.
protocol SupersetLinkable {
    var supersetID: UUID? { get set }
}

extension PlanItem: SupersetLinkable {}

/// Which piece of a superset's white bracket an exercise's card gets: the first card's piece has
/// the top tick, the last card's the bottom tick, and any between are just the line.
enum SupersetBracketPart {
    case top, middle, bottom
}

extension Array where Element: SupersetLinkable {
    static var maxSupersetSize: Int { 4 }

    /// The run of neighbouring items in the same superset as `index` (just `index` if none).
    func supersetRun(containing index: Int) -> ClosedRange<Int> {
        guard let id = self[index].supersetID else { return index...index }
        var start = index, end = index
        while start > 0, self[start - 1].supersetID == id { start -= 1 }
        while end + 1 < count, self[end + 1].supersetID == id { end += 1 }
        return start...end
    }

    func isLinkedToNext(_ index: Int) -> Bool {
        index + 1 < count && self[index].supersetID != nil && self[index].supersetID == self[index + 1].supersetID
    }

    /// Whether `index` and the item after it can be joined without making a group bigger than 4.
    func canLink(after index: Int) -> Bool {
        guard index + 1 < count, !isLinkedToNext(index) else { return false }
        return supersetRun(containing: index).count + supersetRun(containing: index + 1).count <= Self.maxSupersetSize
    }

    /// Joins `index` and the next item into one superset, or splits them apart if already joined.
    func togglingLink(after index: Int) -> [Element] {
        var result = self
        if isLinkedToNext(index) {
            let run = supersetRun(containing: index)
            let newID = UUID()
            for k in (index + 1)...run.upperBound { result[k].supersetID = newID }
        } else if canLink(after: index) {
            let id = UUID()
            for k in supersetRun(containing: index).lowerBound...supersetRun(containing: index + 1).upperBound {
                result[k].supersetID = id
            }
        }
        return result.normalizedSupersets()
    }

    /// Tidies groups after moving or removing items: a group must be neighbours, 2–4 long, and
    /// each group keeps its own ID.
    func normalizedSupersets() -> [Element] {
        var result = self
        var seen = Set<UUID>()
        var i = 0
        while i < result.count {
            guard let id = result[i].supersetID else { i += 1; continue }
            var j = i
            while j + 1 < result.count, result[j + 1].supersetID == id { j += 1 }
            // Split runs longer than 4; a leftover single item stops being a superset.
            for start in stride(from: i, through: j, by: Self.maxSupersetSize) {
                let end = Swift.min(start + Self.maxSupersetSize - 1, j)
                let chunkID: UUID? = end == start ? nil : (seen.contains(id) || start != i ? UUID() : id)
                for k in start...end { result[k].supersetID = chunkID }
                if let chunkID { seen.insert(chunkID) }
            }
            i = j + 1
        }
        return result
    }

    /// The bracket piece for the item at `index` (nil if it isn't in a superset).
    func bracketPart(at index: Int) -> SupersetBracketPart? {
        guard self[index].supersetID != nil else { return nil }
        let run = supersetRun(containing: index)
        guard run.count > 1 else { return nil }
        if index == run.lowerBound { return .top }
        return index == run.upperBound ? .bottom : .middle
    }

    /// Makes the items at `indices` (2–4 of them) one superset, moved together to where the first
    /// of them was, in their current order. They leave any superset they were in.
    func groupedIntoSuperset(_ indices: Set<Int>) -> [Element] {
        guard (2...Self.maxSupersetSize).contains(indices.count), let first = indices.min() else { return self }
        let id = UUID()
        var picked = indices.sorted().map { self[$0] }
        for k in picked.indices { picked[k].supersetID = id }
        var rest: [Element] = []
        var insertAt = 0
        for (i, item) in enumerated() where !indices.contains(i) {
            if i < first { insertAt += 1 }
            rest.append(item)
        }
        rest.insert(contentsOf: picked, at: insertAt)
        return rest.normalizedSupersets()
    }

    /// Undoes the superset the item at `index` is in (they stay where they are).
    func splittingSuperset(containing index: Int) -> [Element] {
        var result = self
        for k in supersetRun(containing: index) { result[k].supersetID = nil }
        return result
    }

    /// "A", "B", … for each superset, in order.
    func supersetLetters() -> [UUID: String] {
        var letters: [UUID: String] = [:]
        for item in self {
            guard let id = item.supersetID, letters[id] == nil else { continue }
            let scalar = UnicodeScalar(UInt8(65 + letters.count % 26))
            letters[id] = String(Character(scalar))
        }
        return letters
    }
}
