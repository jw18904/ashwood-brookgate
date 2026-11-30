import Foundation
import FoundationModels
import SwiftData

/// What happened in one workout, worked out from the user's history: everything Milo's notes
/// are allowed to mention, so the writing never makes things up. Facts are sorted into what
/// went well, what fell short, and a fun comparison for the total weight lifted.
struct DiaryFacts {
    struct WeightChange { let exercise: String; let from: String; let to: String; let by: String }
    struct RepsChange { let exercise: String; let count: Int }
    struct Milestone { let exercise: String; let weight: String }

    var workoutName: String
    var minutes: Int
    var setCount: Int
    var volumeText: String?
    var exercises: [String]

    // Went well
    var milestones: [Milestone] = []
    var prs: [String] = []
    var weightUps: [WeightChange] = []
    var repsUps: [RepsChange] = []
    var firstTimes: [String] = []
    var hardest: String?
    var easiest: String?
    var streakDays = 0

    // Fell short
    var weightDowns: [WeightChange] = []
    var repsDowns: [RepsChange] = []
    var skippedExercises: [String] = []
    var skippedSets = 0
    var plannedSets = 0

    /// Only when something's genuinely notable: the user's all-time total passing something huge
    /// ("…more than the weight of an Airbus A380"), or their biggest workout ever.
    var funFact: String?
    /// How many workouts with this name in the last 30 days, this one included.
    var sameWorkoutCount = 0
    /// Total weight lifted compared with the last workout of the same exercises, in percent.
    var volumeChange: Int?
    var startHour: Int
    var weekday: String
    var firstName: String
    /// Picks between phrasings, so entries vary but stay the same if rewritten.
    var seed: Int

    @MainActor
    init(session: WorkoutSession, store: WorkoutLogStore, now: Date = .now) {
        let calendar = Calendar.current
        let isLift = { (name: String) in !StretchLibrary.isStretch(name) && !CardioLibrary.isCardio(name) }
        let lifted = session.loggedExerciseNames.filter(isLift)
        let volume = session.loggedSets.volumeKg
        let thisSession = session.persistentModelID

        workoutName = session.name
        minutes = max(1, Int(session.duration / 60))
        setCount = session.loggedSets.count
        volumeText = volume > 0 ? SetFormat.kg(volume) : nil
        exercises = lifted
        startHour = calendar.component(.hour, from: session.startedAt)
        weekday = session.startedAt.formatted(.dateTime.weekday(.wide))
        firstName = (UserDefaults.standard.string(forKey: UserProfile.firstNameKey) ?? "")
            .trimmingCharacters(in: .whitespaces)
        seed = Int(session.startedAt.timeIntervalSince1970)

        for name in lifted {
            let today = session.sets(for: name)
            let before = store.lastPerformance(of: name, excluding: session)
            if today.contains(where: store.isPersonalRecord) { prs.append(name) }
            if let feel = today.compactMap(\.feel).last {
                if feel == 5, hardest == nil { hardest = name }
                if feel <= 2, easiest == nil { easiest = name }
            }
            let topNow = today.compactMap(\.weightKg).max() ?? 0

            // A round-number weight lifted on this exercise for the first time.
            let bestEver = store.entries(for: name)
                .filter { $0.session?.persistentModelID != thisSession }
                .compactMap(\.weightKg).max() ?? 0
            if let milestone = Self.milestone(from: bestEver, to: topNow) {
                milestones.append(Milestone(exercise: name, weight: milestone))
            }

            guard !before.isEmpty else {
                firstTimes.append(name)
                continue
            }
            let topBefore = before.compactMap(\.weightKg).max() ?? 0
            if topNow > topBefore + 0.01, topBefore > 0 {
                weightUps.append(WeightChange(exercise: name, from: SetFormat.kg(topBefore), to: SetFormat.kg(topNow),
                                              by: SetFormat.kg(topNow - topBefore)))
            } else if topNow < topBefore - 0.01, topNow > 0 {
                weightDowns.append(WeightChange(exercise: name, from: SetFormat.kg(topBefore), to: SetFormat.kg(topNow),
                                                by: SetFormat.kg(topBefore - topNow)))
            } else if abs(topNow - topBefore) < 0.01 {
                func reps(_ sets: [ExerciseLog]) -> Int {
                    sets.filter { abs(($0.weightKg ?? 0) - topNow) < 0.01 }.map(\.reps).reduce(0, +)
                }
                let change = reps(today) - reps(before)
                if change > 0 { repsUps.append(RepsChange(exercise: name, count: change)) }
                if change < 0 { repsDowns.append(RepsChange(exercise: name, count: -change)) }
            }
        }

        // Planned sets left undone, and exercises not started at all.
        for item in session.plan where isLift(item.exerciseName) {
            let done = session.sets(for: item.exerciseName).count
            plannedSets += item.sets
            skippedSets += max(0, item.sets - done)
            if done == 0 { skippedExercises.append(item.exerciseName) }
        }

        streakDays = Streak.days(logDates: store.logs.map(\.date), now: now)
        let finished = store.sessions.filter { $0.name == session.name && !$0.isActive }
        sameWorkoutCount = finished.filter { now.timeIntervalSince($0.startedAt) < 30 * 24 * 60 * 60 }.count
        // Only compare total weight with a previous workout of the same exercises.
        if let previous = finished.first(where: { $0.startedAt < session.startedAt }),
           Set(previous.loggedExerciseNames) == Set(session.loggedExerciseNames) {
            let before = previous.loggedSets.volumeKg
            if before > 0, volume > 0 {
                volumeChange = Int(((volume - before) / before * 100).rounded())
            }
        }
        let lifetimeBefore = store.logs.filter { $0.session?.persistentModelID != thisSession }.volumeKg
        let earlierWorkouts = store.sessions.filter { !$0.isActive && $0.persistentModelID != thisSession }
        if volume > 0, let giant = Self.giants.last(where: { lifetimeBefore < $0.kg && $0.kg <= lifetimeBefore + volume }) {
            funFact = "Since you started with Milo, you've lifted \(Self.total(lifetimeBefore + volume)) in total: "
                + "more than the weight of \(giant.name)."
        } else if let volumeText, earlierWorkouts.count >= 3,
                  volume > earlierWorkouts.map(\.loggedSets.volumeKg).max() ?? 0 {
            funFact = "Your biggest workout yet: \(volumeText)"
                + (Self.comparison(for: volume, seed: seed).map { ", about the weight of \($0)." } ?? ".")
        }
    }

    /// All-time totals worth celebrating, smallest first: passing one is a moment.
    private static let giants: [(name: String, kg: Double)] = [
        ("an African elephant", 6_000),
        ("a humpback whale", 30_000),
        ("a Boeing 737", 41_000),
        ("the Space Shuttle", 78_000),
        ("a blue whale", 150_000),
        ("a Boeing 747", 180_000),
        ("an Airbus A380", 277_000),
        ("the International Space Station", 420_000),
        ("two Airbus A380s", 554_000),
        ("three Airbus A380s", 831_000),
    ]

    /// "41 tonnes", or "90,390lb" for pound users.
    private static func total(_ kg: Double) -> String {
        guard WeightUnit.current == .kg else { return SetFormat.kg(kg) }
        return "\(Int((kg / 1_000).rounded()).formatted()) tonnes"
    }

    /// The highest round number (every 10kg, or 25lb) passed for the first time, e.g. "60kg".
    private static func milestone(from bestEver: Double, to today: Double) -> String? {
        guard bestEver > 0, today > bestEver else { return nil }
        let unit = WeightUnit.current
        let step: Double = unit == .kg ? 10 : 25
        let mark = (unit.fromKg(today) / step + 0.001).rounded(.down) * step
        guard mark >= step * 2, mark > unit.fromKg(bestEver) + 0.01 else { return nil }
        return SetFormat.kg(unit.toKg(mark))
    }

    /// Things that weigh about as much as a workout's total, e.g. "two hippos".
    private static let things: [(one: String, many: String, kg: Double)] = [
        ("a grand piano", "grand pianos", 450),
        ("a horse", "horses", 500),
        ("a small car", "small cars", 1_200),
        ("a hippo", "hippos", 1_500),
        ("a rhino", "rhinos", 2_300),
        ("an African elephant", "African elephants", 6_000),
        ("a humpback whale", "humpback whales", 30_000),
    ]

    private static func comparison(for volumeKg: Double, seed: Int) -> String? {
        // Only things that come out close to a whole number, so "about" stays honest.
        let fits = things.filter { thing in
            let ratio = volumeKg / thing.kg
            return ratio >= 0.9 && ratio < 8.5 && abs(ratio - ratio.rounded()) / ratio < 0.12
        }
        guard !fits.isEmpty else { return nil }
        let thing = fits[abs(seed) % fits.count]
        let count = Int((volumeKg / thing.kg).rounded())
        let words = ["", "", "two", "three", "four", "five", "six", "seven", "eight"]
        return count <= 1 ? thing.one : "\(words[count]) \(thing.many)"
    }

    /// The facts as labelled sentences for the on-device model, best first in each group.
    var lines: [String] {
        var lines: [String] = []
        func good(_ text: String) { lines.append("Went well: \(text)") }
        func short(_ text: String) { lines.append("Fell short: \(text)") }
        func context(_ text: String) { lines.append("Context: \(text)") }

        milestones.forEach { good("First time ever lifting \($0.weight) on \($0.exercise).") }
        prs.forEach { good("New personal record on \($0).") }
        weightUps.forEach { good("\($0.exercise): the weight went up by \($0.by), from \($0.from) last time to \($0.to) today.") }
        repsUps.forEach { good("\($0.exercise): \($0.count) more \($0.count == 1 ? "rep" : "reps") than last time at the same weight.") }
        if streakDays >= 3 { good("Training streak: \(streakDays) days in a row.") }
        if let hardest { good("\(hardest) was rated 5 out of 5: a full-effort session on it.") }
        if let change = volumeChange, change >= 5 {
            good("Total weight lifted was \(change)% more than the last \(workoutName) workout with the same exercises.")
        }
        firstTimes.forEach { good("First time ever doing \($0).") }
        if let easiest { good("\(easiest) felt easy (rated 1 or 2 out of 5), so there's room to go heavier next time.") }

        weightDowns.forEach { short("\($0.exercise): top weight was \($0.to) today, down from \($0.from) last time.") }
        repsDowns.forEach { short("\($0.exercise): \($0.count) fewer \($0.count == 1 ? "rep" : "reps") than last time at the same weight.") }
        skippedExercises.forEach { short("\($0) was planned but skipped.") }
        if skippedSets > 0, skippedExercises.isEmpty {
            short("\(skippedSets) of the \(plannedSets) planned sets weren't done.")
        }
        if let change = volumeChange, change <= -5 {
            short("Total weight lifted was \(-change)% less than the last \(workoutName) workout with the same exercises.")
        }

        if let funFact { lines.append("Fun fact: \(funFact)") }

        context("\(workoutName) workout on a \(weekday): " + (minutes >= 5 ? "\(minutes) minutes, " : "")
                + "\(setCount) \(setCount == 1 ? "set" : "sets").")
        if !exercises.isEmpty { context("Exercises: \(exercises.joined(separator: ", ")).") }
        if sameWorkoutCount >= 2 { context("\(workoutName) workout number \(sameWorkoutCount) in the last 30 days.") }
        if startHour < 7 { context("Started early, before 7am.") }
        if startHour >= 21 { context("Started late, after 9pm.") }
        if !firstName.isEmpty { context("The lifter's first name is \(firstName).") }
        return lines
    }
}

/// Milo's notes on a finished workout: a few warm, specific lines that celebrate what went well,
/// say plainly (and kindly) what fell short, and end with a fun fact. Written by Apple's
/// on-device model when the phone has Apple Intelligence (private, free and offline), otherwise
/// put together from the same facts.
enum TrainingDiary {
    static func write(_ facts: DiaryFacts) async -> String {
        if SystemLanguageModel.default.isAvailable,
           let text = try? await aiEntry(facts), !text.isEmpty {
            return text
        }
        return templateEntry(facts)
    }

    private static let instructions = """
        You write Milo's notes: a short diary entry about one gym workout, in the voice of an upbeat, \
        encouraging coach who is genuinely pleased for the lifter. Be warm, positive and sincere. Never be \
        sarcastic, ironic, weary or mocking, and never joke at the lifter's expense. Write 3 or 4 short \
        sentences, under 75 words, talking to the lifter as "you". Start with the best thing under \
        "Highlights". If there is anything under "To work on", say it plainly and kindly, with a \
        short, practical pointer for next time; if there is no "To work on", don't add advice or mention it. End \
        with the fun fact if there is one, worded as given; if there isn't one, don't add any trivia or fun \
        facts of your own. Use only the facts given, exactly as stated: never \
        invent or work out numbers, exercises, feelings, advice or events. Write plain flowing prose: no \
        headings or labels such as "Went well" or "Fun fact", and no emojis, hashtags, lists or quotation marks.
        """

    /// The facts under headings, in the order the notes should follow.
    static func prompt(for facts: DiaryFacts) -> String {
        let sections = [("Highlights", "Went well: "), ("To work on", "Fell short: "),
                        ("Fun fact to end on", "Fun fact: "), ("Background, only if useful", "Context: ")]
        var prompt = "Facts about today's workout.\n"
        for (heading, label) in sections {
            let items = facts.lines.filter { $0.hasPrefix(label) }.map { "- " + $0.dropFirst(label.count) }
            if !items.isEmpty {
                prompt += "\n\(heading):\n" + items.joined(separator: "\n") + "\n"
            }
        }
        return prompt + "\nWrite today's notes."
    }

    private static func aiEntry(_ facts: DiaryFacts) async throws -> String {
        let session = LanguageModelSession(instructions: instructions)
        let prompt = prompt(for: facts)
        let response = try await session.respond(to: prompt)
        let text = withoutMadeUpTrivia(tidy(response.content), funFact: facts.funFact)
        return trustworthy(text, prompt: prompt, facts: facts) ? text : ""   // empty: use the template
    }

    /// Rejects an entry that uses a number we didn't give it, or gives advice when nothing fell short:
    /// the small on-device model occasionally does both.
    static func trustworthy(_ text: String, prompt: String, facts: DiaryFacts) -> Bool {
        func numbers(_ string: String) -> Set<String> {
            guard let regex = try? Regex("[0-9]+(?:[.,][0-9]+)*") else { return [] }
            return Set(string.matches(of: regex).map { String(string[$0.range]) })
        }
        guard numbers(text).isSubset(of: numbers(prompt)) else { return false }
        if !facts.lines.contains(where: { $0.hasPrefix("Fell short: ") }) {
            let lower = text.lowercased()
            let advice = ["next time", "next session", "try ", "could have", "focus on", "remember to", "work on"]
            if advice.contains(where: lower.contains) { return false }
        }
        return true
    }

    /// Drops "Did you know…" sentences the model added itself (the fun fact we give it is kept).
    static func withoutMadeUpTrivia(_ text: String, funFact: String?) -> String {
        var sentences: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, _ in
            guard let sentence = sentence?.trimmingCharacters(in: .whitespaces), !sentence.isEmpty else { return }
            let lower = sentence.lowercased()
            let trivia = lower.hasPrefix("did you know") || lower.hasPrefix("fun fact")
            let ours = funFact.map { lower.contains($0.lowercased().prefix(30)) } ?? false
            if !trivia || ours { sentences.append(sentence) }
        }
        return sentences.joined(separator: " ")
    }

    /// One paragraph, without any section labels the model copied over, sentences capitalised.
    static func tidy(_ text: String) -> String {
        var text = text
        for label in ["Highlights:", "To work on:", "Fun fact to end on:", "What went well:", "What fell short:",
                      "Went well:", "Fell short:", "Fun fact:", "Background:"] {
            text = text.replacingOccurrences(of: label, with: "", options: .caseInsensitive)
        }
        text = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"“” "))
        var result = ""
        var capitaliseNext = true
        for character in text {
            if capitaliseNext, character.isLetter {
                result += character.uppercased()
                capitaliseNext = false
            } else {
                result.append(character)
                if ".!?".contains(character) { capitaliseNext = true } else if !character.isWhitespace { capitaliseNext = false }
            }
        }
        return result
    }

    /// The same facts, put together without the model.
    static func templateEntry(_ f: DiaryFacts) -> String {
        func pick(_ options: [String], _ salt: Int = 0) -> String {
            options[abs(f.seed &+ salt) % options.count]
        }
        func more(_ n: Int) -> String { n == 1 ? "1 more rep" : "\(n) more reps" }
        func fewer(_ n: Int) -> String { n == 1 ? "1 fewer rep" : "\(n) fewer reps" }

        var sentences: [String] = []

        // The best thing that happened.
        if let milestone = f.milestones.first {
            sentences.append("Big moment: your first time ever lifting \(milestone.weight) on \(milestone.exercise).")
        } else if let pr = f.prs.first {
            sentences.append(pick(["New personal record on \(pr). Brilliant work.",
                                   "You set a new personal record on \(pr) today. Well done."]))
        } else if let up = f.weightUps.first {
            sentences.append("You moved up to \(up.to) on \(up.exercise), \(up.by) more than last time. Great progress.")
        } else if let up = f.repsUps.first {
            sentences.append("You got \(more(up.count)) on \(up.exercise) at the same weight. That's real progress.")
        } else if let first = f.firstTimes.first {
            sentences.append("Great to see you take on \(first) for the first time.")
        } else {
            sentences.append("Solid session: \(f.setCount) sets of \(f.workoutName) done.")
        }

        // What fell short, with a pointer; otherwise more good news.
        if let down = f.weightDowns.first {
            sentences.append("\(down.exercise) was a little lighter today, \(down.to) against \(down.from) last time, so aim to get back to \(down.from) next session.")
        } else if let down = f.repsDowns.first {
            sentences.append("You got \(fewer(down.count)) on \(down.exercise) than last time at the same weight, so keep the weight and aim to match it next session.")
        } else if let skipped = f.skippedExercises.first {
            sentences.append("\(skipped) was skipped today, so make it a priority next time.")
        } else if f.skippedSets > 0 {
            sentences.append("\(f.skippedSets) of the \(f.plannedSets) planned sets weren't done; finishing them next time will keep you progressing.")
        } else if f.streakDays >= 3 {
            sentences.append("That's \(f.streakDays) days in a row. Brilliant consistency.")
        } else if let hardest = f.hardest {
            sentences.append("You gave \(hardest) everything you had.")
        }

        if let funFact = f.funFact { sentences.append(funFact) }
        return sentences.joined(separator: " ")
    }
}
