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

    /// What the notes are built from: the one best thing on a single exercise, one concrete target
    /// for next time, and (after a short or tough workout) a word about showing up.
    var highlight: String?
    var nextTime: String?
    var showingUp: String?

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

        // The highlight: the best thing that happened on one exercise.
        var highlightExercise: String?
        if let milestone = milestones.first {
            highlight = "Your first time ever lifting \(milestone.weight) on \(milestone.exercise)."
            highlightExercise = milestone.exercise
        } else if let pr = prs.first {
            highlight = "A new personal record on \(pr)."
            highlightExercise = pr
        } else if let up = weightUps.first {
            highlight = "\(up.exercise) went up from \(up.from) to \(up.to)."
            highlightExercise = up.exercise
        } else if let up = repsUps.first {
            highlight = "\(up.count) more \(up.count == 1 ? "rep" : "reps") on \(up.exercise) than last time at the same weight."
            highlightExercise = up.exercise
        } else if let first = firstTimes.first {
            highlight = "Your first go at \(first)."
            highlightExercise = first
        } else if let top = session.loggedSets.filter({ isLift($0.exerciseName) })
                    .max(by: { ($0.weightKg ?? 0) < ($1.weightKg ?? 0) }),
                  let kg = top.weightKg, kg > 0 {
            highlight = "Top lift today: \(top.exerciseName) at \(SetFormat.kg(kg)) for \(top.reps) reps."
            highlightExercise = top.exerciseName
        }

        // One target for next time: put right what fell short, otherwise Milo's next step on a
        // lift that's ready to move on (a different one from the highlight where possible).
        if let down = weightDowns.first {
            nextTime = "Next time on \(down.exercise), aim to get back to \(down.from) (\(down.to) today)."
        } else if let down = repsDowns.first {
            nextTime = "Next time on \(down.exercise), keep the weight and aim to match last time's reps."
        } else if let skipped = skippedExercises.first {
            nextTime = "Next time, make \(skipped) a priority: it was skipped today."
        } else {
            let steps = lifted.compactMap { name -> (name: String, advice: Suggestion)? in
                guard ExerciseLibrary.exercise(named: name)?.isTimed == false,
                      let advice = Progression.suggest(for: name, store: store) else { return nil }
                return (name, advice)
            }
            let ready = steps.filter { $0.advice.trend == .weightUp } + steps.filter { $0.advice.trend == .repsUp }
            if let step = ready.first(where: { $0.name != highlightExercise }) ?? ready.first {
                let reps = step.advice.reps
                if step.advice.trend == .weightUp, let kg = step.advice.weightKg {
                    nextTime = "Next time on \(step.name), go up to \(SetFormat.kg(kg)) and aim for \(reps) reps."
                } else if let kg = step.advice.weightKg {
                    nextTime = "Next time on \(step.name), stay at \(SetFormat.kg(kg)) and aim for \(reps) reps."
                } else {
                    nextTime = "Next time on \(step.name), aim for \(reps) reps."
                }
            } else if let easiest {
                nextTime = "\(easiest) felt easy, so try a little more weight on it next time."
            }
        }

        // A tough session (a max-effort rating, or below last time) or a short one: showing up counts.
        let tough = hardest != nil || !weightDowns.isEmpty || !repsDowns.isEmpty
        let short = minutes < 20 || setCount <= 6
        if tough {
            showingUp = [
                "You weren't feeling it, but you still showed up. That's where progress comes from.",
                "A tough one today, and you still got it done. That's where progress comes from.",
                "Not your easiest session, but you showed up anyway. That's how progress gets made.",
            ][abs(seed) % 3]
        } else if short {
            showingUp = [
                "You were short on time and still showed up.",
                "Not much time today, and you still showed up. That counts.",
                "A quick one, but you made it in. That counts.",
            ][abs(seed) % 3]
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

    /// The facts as labelled sentences for the on-device model.
    var lines: [String] {
        var lines: [String] = []
        if let highlight { lines.append("Best: \(highlight)") }
        if let nextTime { lines.append("Next time: \(nextTime)") }
        if let showingUp { lines.append("Showing up: \(showingUp)") }
        if let funFact { lines.append("Fun fact: \(funFact)") }
        lines.append("Context: \(workoutName) on a \(weekday), \(setCount) \(setCount == 1 ? "set" : "sets").")
        if !firstName.isEmpty { lines.append("Context: The lifter's first name is \(firstName).") }
        return lines
    }
}

/// Milo's notes on a finished workout: short and dense. The best exercise, one target for next
/// time, a word about showing up after a short or tough session, and (rarely) a fun fact.
/// Written by Apple's on-device model when the phone has Apple Intelligence (private, free and
/// offline), otherwise put together from the same facts.
enum TrainingDiary {
    static func write(_ facts: DiaryFacts) async -> String {
        if SystemLanguageModel.default.isAvailable {
            // The small model sometimes slips; one more go, then the template.
            for _ in 0..<2 {
                if let text = try? await aiEntry(facts), !text.isEmpty { return text }
            }
        }
        return templateEntry(facts)
    }

    private static let instructions = """
        You write Milo's notes: a short diary entry about one gym workout, from an upbeat, sincere coach, \
        talking to the lifter as "you" (if you use their name, only once, as in "Jack, you…"). Keep it dense: 2 to 4 short sentences, under 60 words. First, the \
        best exercise today, with its numbers. Then the target for next time, as a clear, practical step. \
        If there is a "Showing up" line, include it, kept close to as written. If there is a fun fact, finish \
        with it, worded as given; otherwise add no trivia. No filler verdicts: never end a sentence or clause \
        with "is" or "was" plus an adjective (like "is incredible", "was impressive", "is such a win"), and \
        don't add lines like "showing how strong you are". Let the facts do the praising. Never be \
        sarcastic, ironic, weary or mocking. Use only the facts given, exactly as stated: never invent or \
        work out numbers, exercises, feelings, advice or events. Plain flowing prose: no headings or labels, \
        no emojis, lists or quotation marks.
        """

    /// The facts under headings, in the order the notes should follow.
    static func prompt(for facts: DiaryFacts) -> String {
        let sections = [("Best exercise today", "Best: "), ("Target for next time", "Next time: "),
                        ("Showing up", "Showing up: "), ("Fun fact to finish on", "Fun fact: "),
                        ("Background, only if useful", "Context: ")]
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
        let text = grounded(withoutMadeUpTrivia(withoutTackedOnPraise(tidy(response.content)), funFact: facts.funFact),
                            facts: facts)
        return trustworthy(text, prompt: prompt, facts: facts) ? text : ""   // empty: try again or use the template
    }

    /// Drops praise tacked on with a dash: "…a new personal record—strong work." → "…a new personal record."
    static func withoutTackedOnPraise(_ text: String) -> String {
        guard let regex = try? Regex("(?i)\\s*[—–-]+\\s*(?:that's\\s+|that is\\s+)?(?:strong|great|nice|solid|good|brilliant|amazing)"
                                     + "(?:\\s+(?:work|job|stuff|going|effort))?(?=[.!?])") else { return text }
        return text.replacing(regex, with: "")
    }

    /// Keeps only sentences tied to the facts: ones naming an exercise or the lifter, using a number,
    /// or repeating one of the given lines. The small model likes to tack on general claims of its
    /// own ("Your body adapts fastest when…") or copy the background.
    static func grounded(_ text: String, facts: DiaryFacts) -> String {
        let given = facts.lines.filter { !$0.hasPrefix("Context: ") }.joined(separator: " ").lowercased()
        let names = (facts.exercises + facts.skippedExercises).map { $0.lowercased() }
            + (facts.firstName.isEmpty ? [] : [facts.firstName.lowercased()])
        var kept: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sentence, _, _, _ in
            guard let sentence = sentence?.trimmingCharacters(in: .whitespaces), !sentence.isEmpty else { return }
            let lower = sentence.lowercased()
            let core = lower.trimmingCharacters(in: CharacterSet(charactersIn: ".!? "))
            guard !core.contains(" on a \(facts.weekday.lowercased())") else { return }   // the background, copied
            if names.contains(where: lower.contains) || given.contains(core) || lower.contains(where: \.isNumber) {
                kept.append(sentence)
            }
        }
        return kept.joined(separator: " ")
    }

    /// Rejects an entry that uses a number we didn't give it, pads with verdicts like "is incredible",
    /// runs long, or gives advice when there's no target for next time: the small on-device model
    /// occasionally does each.
    static func trustworthy(_ text: String, prompt: String, facts: DiaryFacts) -> Bool {
        func numbers(_ string: String) -> Set<String> {
            guard let regex = try? Regex("[0-9]+(?:[.,][0-9]+)*") else { return [] }
            return Set(string.matches(of: regex).map { String(string[$0.range]) })
        }
        guard numbers(text).isSubset(of: numbers(prompt)), !hasFiller(text) else { return false }
        guard text.split(whereSeparator: \.isWhitespace).count <= 80 else { return false }
        // Nothing important left out: the target for next time, and the showing-up line.
        let lower = text.lowercased()
        if facts.nextTime != nil, !lower.contains("next time") { return false }
        if let showingUp = facts.showingUp, let first = showingUp.split(separator: ".").first,
           !lower.contains(first.lowercased()) { return false }
        if facts.nextTime == nil {
            let lower = text.lowercased()
            let advice = ["next time", "next session", "try ", "could have", "focus on", "remember to", "work on"]
            if advice.contains(where: lower.contains) { return false }
        }
        return true
    }

    /// Empty verdicts that waste space: "is incredible", "was such a win", "showing how strong you are".
    static func hasFiller(_ text: String) -> Bool {
        let lower = text.lowercased()
        let praise = "incredible|amazing|awesome|impressive|fantastic|great|huge|brilliant|remarkable|outstanding|"
            + "excellent|wonderful|phenomenal|superb|massive|special|tremendous|stunning|epic|win|big deal|"
            + "inspiring|admirable|commendable|notable|significant"
        let pattern = "\\b(is|was|are|were)\\s+(so\\s+|really\\s+|truly\\s+|very\\s+|absolutely\\s+|such\\s+|quite\\s+)*"
            + "(a\\s+|an\\s+)?(\(praise))\\b"
        if let regex = try? Regex(pattern), lower.contains(regex) { return true }
        return ["showing how", "shows how", "testament to", "speaks volumes"].contains(where: lower.contains)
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
        for label in ["Best exercise today:", "Target for next time:", "Showing up:", "Fun fact to finish on:",
                      "Best:", "Next time:", "Fun fact:", "Background:"] {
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

    /// The same facts, put together without the model (they're written as sentences for this).
    static func templateEntry(_ f: DiaryFacts) -> String {
        let sentences = [f.highlight, f.nextTime, f.showingUp, f.funFact].compactMap { $0 }
        return sentences.isEmpty ? "Workout logged: \(f.setCount) \(f.setCount == 1 ? "set" : "sets")." : sentences.joined(separator: " ")
    }
}
