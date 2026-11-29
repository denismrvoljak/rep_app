import Foundation
import SwiftData

// MARK: - Per set / entry / workout numbers

extension SetGroup {
    var setCount: Int { max(sets, 1) }

    /// kg moved: weight × reps × sets.
    var volume: Double {
        guard let w = weight, let r = reps else { return 0 }
        return w * Double(r) * Double(setCount)
    }

    var totalReps: Int { (reps ?? 0) * setCount }

    /// Epley estimate, only for sensible rep ranges.
    var estimatedOneRepMax: Double? {
        guard let w = weight, w > 0, let r = reps, r > 0, r <= 15 else { return nil }
        return r == 1 ? w : w * (1 + Double(r) / 30)
    }

    var isEmpty: Bool { weight == nil && reps == nil && seconds == nil && meters == nil }

    /// "70 kg 3×8", "87.5 kg × 4", "3×15", "65 s", "10 min · 1.88 km"
    var summary: String {
        var parts: [String] = []
        let multi = setCount > 1
        if let w = weight {
            parts.append(Fmt.weight(w))
        }
        if let r = reps {
            if multi {
                parts.append("\(setCount)×\(r)")
            } else {
                parts.append(weight == nil ? "\(r) reps" : "× \(r)")
            }
        }
        var effort: [String] = []
        if let s = seconds { effort.append(Fmt.duration(s)) }
        if let m = meters { effort.append(Fmt.distance(m)) }
        if !effort.isEmpty {
            let text = effort.joined(separator: " · ")
            parts.append(multi && reps == nil ? "\(setCount)×\(text)" : text)
        } else if multi && reps == nil {
            parts.append("\(setCount) sets")
        }
        return parts.isEmpty ? "—" : parts.joined(separator: " ")
    }
}

extension WorkoutEntry {
    var name: String { exercise?.name ?? "Deleted exercise" }
    var category: ExerciseCategory { exercise?.category ?? .core }
    var tracking: TrackingMode { exercise?.tracking ?? .strength }

    var volume: Double { sets.reduce(0) { $0 + $1.volume } }
    var setCount: Int { sets.reduce(0) { $0 + $1.setCount } }
    var totalReps: Int { sets.reduce(0) { $0 + $1.totalReps } }
    var bestWeight: Double? { sets.compactMap(\.weight).max() }
    var bestE1RM: Double? { sets.compactMap(\.estimatedOneRepMax).max() }
    var longestSeconds: Int? { sets.compactMap(\.seconds).max() }
    var totalMeters: Double? {
        let m = sets.compactMap { s in s.meters.map { $0 * Double(s.setCount) } }
        return m.isEmpty ? nil : m.reduce(0, +)
    }

    /// The set group with the heaviest weight (ties broken by reps).
    var topSet: SetGroup? {
        sets.filter { $0.weight != nil }.max { a, b in
            (a.weight ?? 0, a.reps ?? 0) < (b.weight ?? 0, b.reps ?? 0)
        }
    }

    var summary: String {
        sets.isEmpty ? "—" : sets.map(\.summary).joined(separator: ", ")
    }
}

extension Workout {
    var volume: Double { entries.reduce(0) { $0 + $1.volume } }
    var setCount: Int { entries.reduce(0) { $0 + $1.setCount } }
    var totalReps: Int { entries.reduce(0) { $0 + $1.totalReps } }

    /// Distinct categories in the order they appear.
    var categories: [ExerciseCategory] {
        var seen: [ExerciseCategory] = []
        for e in sortedEntries where !seen.contains(e.category) { seen.append(e.category) }
        return seen
    }

    var exerciseNames: String {
        sortedEntries.map(\.name).joined(separator: ", ")
    }
}

// MARK: - History queries

enum Analytics {
    /// Entries of an exercise, oldest first.
    static func history(of exercise: Exercise) -> [WorkoutEntry] {
        exercise.entries
            .filter { $0.workout != nil }
            .sorted { ($0.workout?.date ?? .distantPast) < ($1.workout?.date ?? .distantPast) }
    }

    /// The most recent time this exercise was done before `date`, outside `workout`.
    static func previousEntry(for exercise: Exercise, before date: Date, excluding workout: Workout?) -> WorkoutEntry? {
        let excluded = workout?.persistentModelID
        return exercise.entries
            .filter { e in
                guard let w = e.workout, w.persistentModelID != excluded else { return false }
                return w.date < date
            }
            .max { ($0.workout?.date ?? .distantPast) < ($1.workout?.date ?? .distantPast) }
    }

    /// True when the entry's heaviest weight beats every earlier session (first session doesn't count).
    static func isWeightPR(_ entry: WorkoutEntry) -> Bool {
        guard let exercise = entry.exercise, let date = entry.workout?.date, let best = entry.bestWeight else { return false }
        let earlier = exercise.entries.filter { e in
            guard let d = e.workout?.date else { return false }
            return d < date
        }
        let previousBest = earlier.compactMap(\.bestWeight).max()
        guard let previousBest else { return false }
        return best > previousBest
    }

    /// Latest earlier workout with the same title, for "vs last time" comparisons.
    static func previousSimilar(to workout: Workout, in workouts: [Workout]) -> Workout? {
        let title = workout.title.lowercased().trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return nil }
        return workouts
            .filter { $0.date < workout.date && $0.title.lowercased().trimmingCharacters(in: .whitespaces) == title }
            .max { $0.date < $1.date }
    }

    struct WeekBucket: Identifiable {
        var id: Date { start }
        let start: Date
        let count: Int
        let volume: Double
    }

    static func weeklyBuckets(_ workouts: [Workout], weeks: Int, now: Date = .now) -> [WeekBucket] {
        let cal = Calendar.current
        guard let thisWeek = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        return (0..<weeks).reversed().compactMap { offset in
            guard let start = cal.date(byAdding: .weekOfYear, value: -offset, to: thisWeek),
                  let end = cal.date(byAdding: .day, value: 7, to: start) else { return nil }
            let inWeek = workouts.filter { $0.date >= start && $0.date < end }
            return WeekBucket(start: start, count: inWeek.count, volume: inWeek.reduce(0) { $0 + $1.volume })
        }
    }

    /// Consecutive weeks with at least one workout, counting back from this week
    /// (or last week, so the streak survives until this week is over).
    static func weekStreak(_ workouts: [Workout], now: Date = .now) -> Int {
        let cal = Calendar.current
        let weeks = Set(workouts.compactMap { cal.dateInterval(of: .weekOfYear, for: $0.date)?.start })
        guard var cursor = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return 0 }
        if !weeks.contains(cursor) {
            guard let last = cal.date(byAdding: .weekOfYear, value: -1, to: cursor) else { return 0 }
            cursor = last
        }
        var streak = 0
        while weeks.contains(cursor) {
            streak += 1
            guard let prev = cal.date(byAdding: .weekOfYear, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return streak
    }

    struct CategoryShare: Identifiable {
        var id: ExerciseCategory { category }
        let category: ExerciseCategory
        let sets: Int
    }

    static func categorySplit(_ workouts: [Workout]) -> [CategoryShare] {
        var counts: [ExerciseCategory: Int] = [:]
        for w in workouts {
            for e in w.entries { counts[e.category, default: 0] += max(e.setCount, 1) }
        }
        return counts.map { CategoryShare(category: $0.key, sets: $0.value) }
            .sorted { $0.sets > $1.sets }
    }

    struct Record: Identifiable {
        var id: PersistentIdentifier { exercise.persistentModelID }
        let exercise: Exercise
        let set: SetGroup
        let date: Date
        let sessions: Int
    }

    /// Best set (by estimated 1RM, falling back to weight) for every strength exercise.
    static func records(_ exercises: [Exercise]) -> [Record] {
        exercises.compactMap { ex -> Record? in
            guard ex.tracking == .strength else { return nil }
            var best: (SetGroup, Date, Double)?
            var sessions = 0
            for entry in ex.entries {
                guard let date = entry.workout?.date else { continue }
                sessions += 1
                for s in entry.sets {
                    guard let w = s.weight, w > 0 else { continue }
                    let score = s.estimatedOneRepMax ?? w
                    if best == nil || score > best!.2 { best = (s, date, score) }
                }
            }
            guard let best else { return nil }
            return Record(exercise: ex, set: best.0, date: best.1, sessions: sessions)
        }
        .sorted { $0.sessions == $1.sessions ? $0.exercise.name < $1.exercise.name : $0.sessions > $1.sessions }
    }
}
