import Foundation
import FoundationModels

/// What happened in one workout, worked out from the user's history: everything Milo's diary
/// entry is allowed to mention, so the writing never makes things up.
struct DiaryFacts {
    struct WeightUp { let exercise: String; let from: String; let to: String; let by: String }
    struct RepsUp { let exercise: String; let extra: Int }

    var workoutName: String
    var minutes: Int
    var setCount: Int
    var volumeText: String?
    var exercises: [String]
    var prs: [String] = []
    var weightUps: [WeightUp] = []
    var repsUps: [RepsUp] = []
    var firstTimes: [String] = []
    var streakDays = 0
    /// How many workouts with this name in the last 30 days, this one included.
    var sameWorkoutCount = 0
    /// Total weight lifted compared with the last workout of the same name, in percent.
    var volumeChange: Int?
    var hardest: String?
    var easiest: String?
    var startHour: Int
    var weekday: String
    var firstName: String
    /// Picks between phrasings, so entries vary but stay the same if rewritten.
    var seed: Int

    @MainActor
    init(session: WorkoutSession, store: WorkoutLogStore, now: Date = .now) {
        let calendar = Calendar.current
        let lifted = session.loggedExerciseNames.filter { !StretchLibrary.isStretch($0) && !CardioLibrary.isCardio($0) }
        let volume = session.loggedSets.volumeKg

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
            guard !before.isEmpty else {
                firstTimes.append(name)
                continue
            }
            let topNow = today.compactMap(\.weightKg).max() ?? 0
            let topBefore = before.compactMap(\.weightKg).max() ?? 0
            if topNow > topBefore + 0.01, topBefore > 0 {
                weightUps.append(WeightUp(exercise: name, from: SetFormat.kg(topBefore), to: SetFormat.kg(topNow),
                                          by: SetFormat.kg(topNow - topBefore)))
            } else if abs(topNow - topBefore) < 0.01 {
                func reps(_ sets: [ExerciseLog]) -> Int {
                    sets.filter { abs(($0.weightKg ?? 0) - topNow) < 0.01 }.map(\.reps).reduce(0, +)
                }
                let extra = reps(today) - reps(before)
                if extra > 0 { repsUps.append(RepsUp(exercise: name, extra: extra)) }
            }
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
    }

    /// The facts as plain sentences for the on-device model, most interesting first.
    var lines: [String] {
        var lines: [String] = []
        lines += prs.map { "New personal record on \($0)." }
        lines += weightUps.map { "\($0.exercise): the weight went up by \($0.by), from \($0.from) last time to \($0.to) today." }
        lines += repsUps.map { "\($0.exercise): \($0.extra) more \($0.extra == 1 ? "rep" : "reps") than last time at the same weight." }
        if streakDays >= 3 { lines.append("Training streak: \(streakDays) days in a row.") }
        if let hardest { lines.append("\(hardest) was rated 5 out of 5: maximum effort.") }
        lines += firstTimes.map { "First time ever doing \($0)." }
        if let change = volumeChange, abs(change) >= 5 {
            lines.append("Total weight lifted was \(abs(change))% \(change > 0 ? "more" : "less") than the last \(workoutName) workout with the same exercises.")
        }
        if sameWorkoutCount >= 2 { lines.append("\(workoutName) workout number \(sameWorkoutCount) in the last 30 days.") }
        if startHour < 7 { lines.append("Started early, before 7am.") }
        if startHour >= 21 { lines.append("Started late, after 9pm.") }
        if let easiest { lines.append("\(easiest) was rated as feeling easy.") }
        lines.append("Workout: \(workoutName), on a \(weekday). \(minutes) \(minutes == 1 ? "minute" : "minutes"), "
                     + "\(setCount) \(setCount == 1 ? "set" : "sets")" + (volumeText.map { ", \($0) lifted in total." } ?? "."))
        if !exercises.isEmpty { lines.append("Exercises: \(exercises.joined(separator: ", ")).") }
        if !firstName.isEmpty { lines.append("The lifter's first name is \(firstName).") }
        return lines
    }
}

/// Milo's notes on a finished workout: two or three specific, slightly cheeky lines. Written by
/// Apple's on-device model when the phone has Apple Intelligence (private, free and offline),
/// otherwise put together from the same facts.
enum TrainingDiary {
    static func write(_ facts: DiaryFacts) async -> String {
        if SystemLanguageModel.default.isAvailable,
           let text = try? await aiEntry(facts), !text.isEmpty {
            return text
        }
        return templateEntry(facts)
    }

    private static let instructions = """
        You write Milo's training diary: a short entry about one gym workout, in the voice of a warm, \
        witty training partner with a dry British sense of humour. Write 2 or 3 sentences, under 55 words. \
        Talk to the lifter as "you". The facts are listed from most to least interesting: lead with the \
        first one and mention two or three at most. Use only the facts given, exactly as stated: never \
        invent or work out numbers, exercises, feelings or events. No emojis, hashtags, headings, lists or \
        quotation marks.
        """

    private static func aiEntry(_ facts: DiaryFacts) async throws -> String {
        let session = LanguageModelSession(instructions: instructions)
        let prompt = "Facts about today's workout:\n"
            + facts.lines.map { "- \($0)" }.joined(separator: "\n")
            + "\n\nWrite today's diary entry."
        let response = try await session.respond(to: prompt)
        return response.content
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"“”"))
    }

    /// The same facts, put together without the model.
    static func templateEntry(_ f: DiaryFacts) -> String {
        func pick(_ options: [String], _ salt: Int = 0) -> String {
            options[abs(f.seed &+ salt) % options.count]
        }

        var sentences: [String] = []
        if let pr = f.prs.first {
            sentences.append(pick(["New personal record on \(pr). Write that one in pen.",
                                   "A PR on \(pr). Not bad for a \(f.weekday).",
                                   "\(pr) just got a new personal best, and the bar noticed."]))
        } else if let up = f.weightUps.first {
            sentences.append(pick(["\(up.exercise) went from \(up.from) to \(up.to). Your muscles got the memo.",
                                   "Up to \(up.to) on \(up.exercise). Small jumps, big story."]))
        } else if let reps = f.repsUps.first {
            sentences.append(pick(["\(reps.extra) more \(reps.extra == 1 ? "rep" : "reps") on \(reps.exercise) at the same weight. Quietly heroic.",
                                   "Same weight on \(reps.exercise), \(reps.extra) more \(reps.extra == 1 ? "rep" : "reps"). That's how it's done."]))
        } else if let first = f.firstTimes.first {
            sentences.append("First go at \(first). Everyone starts somewhere, and you started today.")
        } else {
            sentences.append(pick(["\(f.setCount) sets of \(f.workoutName) in the bank.",
                                   "\(f.workoutName) done: \(f.setCount) sets in \(f.minutes) minutes."]))
        }

        if f.streakDays >= 3 {
            sentences.append(pick(["That's \(f.streakDays) days in a row. Somebody's committed.",
                                   "Day \(f.streakDays) of the streak. Don't look now, but this is a habit."], 1))
        } else if let hardest = f.hardest {
            sentences.append("\(hardest) took everything you had. Respect.")
        } else if let change = f.volumeChange, change >= 5 {
            sentences.append("You shifted \(change)% more than last \(f.workoutName) day.")
        } else if f.sameWorkoutCount >= 3 {
            sentences.append("\(f.workoutName) number \(f.sameWorkoutCount) this month. Consistency looks good on you.")
        } else if f.startHour < 7 {
            sentences.append("And all before 7am. The rest of the world is still asleep.")
        } else {
            sentences.append(pick(["Rest up, eat something decent, and go again.",
                                   "Now go and eat something with protein in it.",
                                   "Future you says thanks."], 2))
        }
        return sentences.joined(separator: " ")
    }
}
