import Foundation
import SwiftData

/// Plain-JSON form of the whole log. Used for the bundled 2026 seed, backups and restore.
struct LogArchive: Codable {
    var version: Int = 1
    var exercises: [ExerciseRecord] = []
    var workouts: [WorkoutRecord] = []

    struct ExerciseRecord: Codable {
        var name: String
        var category: String
        var track: String?
    }

    struct WorkoutRecord: Codable {
        var date: String
        var title: String
        var notes: String?
        var durationMinutes: Int?
        var entries: [EntryRecord]
    }

    struct EntryRecord: Codable {
        var exercise: String
        var note: String?
        var groups: [GroupRecord]
    }

    struct GroupRecord: Codable {
        var weight: Double?
        var reps: Int?
        var sets: Int?
        var seconds: Int?
        var meters: Double?
    }
}

enum LogArchiveIO {
    enum ImportError: LocalizedError {
        case missingSeed
        var errorDescription: String? { "The bundled workout log is missing from the app." }
    }

    // MARK: Dates ("2026-02-08" or "2026-02-08T18:30")

    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = format
        return f
    }

    private static let dayTime = formatter("yyyy-MM-dd'T'HH:mm")
    private static let dayOnly = formatter("yyyy-MM-dd")

    static func parseDate(_ string: String) -> Date? {
        if let d = dayTime.date(from: string) { return d }
        if let d = dayOnly.date(from: string) {
            return Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: d) ?? d
        }
        return ISO8601DateFormatter().date(from: string)
    }

    static func string(from date: Date) -> String { dayTime.string(from: date) }
    static func dayString(from date: Date) -> String { dayOnly.string(from: date) }

    // MARK: Read / write

    static func bundledSeed() throws -> LogArchive {
        guard let url = Bundle.main.url(forResource: "SeedWorkouts", withExtension: "json") else {
            throw ImportError.missingSeed
        }
        return try decode(Data(contentsOf: url))
    }

    static func decode(_ data: Data) throws -> LogArchive {
        try JSONDecoder().decode(LogArchive.self, from: data)
    }

    static func encode(_ archive: LogArchive) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(archive)
    }

    static func makeArchive(workouts: [Workout], exercises: [Exercise]) -> LogArchive {
        var archive = LogArchive()
        for ex in exercises.sorted(by: { $0.name < $1.name }) {
            archive.exercises.append(LogArchive.ExerciseRecord(name: ex.name, category: ex.categoryRaw, track: ex.trackingRaw))
        }
        for w in workouts.sorted(by: { $0.date < $1.date }) {
            var entries: [LogArchive.EntryRecord] = []
            for e in w.sortedEntries {
                let groups: [LogArchive.GroupRecord] = e.sets.map { s in
                    LogArchive.GroupRecord(weight: s.weight, reps: s.reps, sets: s.sets, seconds: s.seconds, meters: s.meters)
                }
                entries.append(LogArchive.EntryRecord(exercise: e.name, note: e.note.isEmpty ? nil : e.note, groups: groups))
            }
            archive.workouts.append(LogArchive.WorkoutRecord(
                date: string(from: w.date),
                title: w.title,
                notes: w.notes.isEmpty ? nil : w.notes,
                durationMinutes: w.durationMinutes,
                entries: entries
            ))
        }
        return archive
    }

    /// Adds the archive's workouts to the store. Workouts that already exist
    /// (same day + same title) are skipped, so importing twice is harmless.
    /// Returns the number of workouts added.
    @discardableResult
    static func importArchive(_ archive: LogArchive, into context: ModelContext) throws -> Int {
        var exercisesByName: [String: Exercise] = [:]
        for ex in try context.fetch(FetchDescriptor<Exercise>()) {
            exercisesByName[ex.name.lowercased()] = ex
        }

        func exercise(named name: String, category: String? = nil, track: String? = nil) -> Exercise {
            if let existing = exercisesByName[name.lowercased()] { return existing }
            let ex = Exercise(
                name: name,
                category: category.flatMap(ExerciseCategory.init(rawValue:)) ?? .core,
                tracking: track.flatMap(TrackingMode.init(rawValue:)) ?? .strength
            )
            context.insert(ex)
            exercisesByName[name.lowercased()] = ex
            return ex
        }

        for record in archive.exercises {
            _ = exercise(named: record.name, category: record.category, track: record.track)
        }

        var existing = Set<String>()
        for w in try context.fetch(FetchDescriptor<Workout>()) {
            existing.insert(dayString(from: w.date) + "|" + w.title.lowercased())
        }

        var added = 0
        for record in archive.workouts {
            guard let date = parseDate(record.date) else { continue }
            let key = dayString(from: date) + "|" + record.title.lowercased()
            if existing.contains(key) { continue }
            existing.insert(key)

            let workout = Workout(date: date, title: record.title, notes: record.notes ?? "")
            workout.durationMinutes = record.durationMinutes
            context.insert(workout)
            for (index, e) in record.entries.enumerated() {
                let entry = WorkoutEntry(
                    position: index,
                    sets: e.groups.map {
                        SetGroup(weight: $0.weight, reps: $0.reps, sets: max($0.sets ?? 1, 1),
                                 seconds: $0.seconds, meters: $0.meters)
                    },
                    note: e.note ?? ""
                )
                context.insert(entry)
                entry.workout = workout
                entry.exercise = exercise(named: e.exercise)
            }
            added += 1
        }
        try context.save()
        return added
    }

    static func deleteEverything(in context: ModelContext) throws {
        for w in try context.fetch(FetchDescriptor<Workout>()) { context.delete(w) }
        for e in try context.fetch(FetchDescriptor<WorkoutEntry>()) { context.delete(e) }
        for x in try context.fetch(FetchDescriptor<Exercise>()) { context.delete(x) }
        try context.save()
    }
}
