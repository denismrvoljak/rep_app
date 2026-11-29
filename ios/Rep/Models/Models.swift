import Foundation
import SwiftData

enum ExerciseCategory: String, CaseIterable, Identifiable, Codable {
    case chest, back, shoulders, arms, legs, core, cardio, mobility

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// What gets logged for an exercise.
enum TrackingMode: String, CaseIterable, Identifiable, Codable {
    case strength   // kg × reps
    case time       // holds: plank, handstand
    case cardio     // duration + distance

    var id: String { rawValue }

    var title: String {
        switch self {
        case .strength: return "Weight & reps"
        case .time: return "Time"
        case .cardio: return "Time & distance"
        }
    }
}

@Model
final class Exercise {
    var name: String = ""
    var categoryRaw: String = ExerciseCategory.chest.rawValue
    var trackingRaw: String = TrackingMode.strength.rawValue
    var createdAt: Date = Date()

    @Relationship(deleteRule: .nullify, inverse: \WorkoutEntry.exercise)
    var entries: [WorkoutEntry] = []

    init(name: String, category: ExerciseCategory, tracking: TrackingMode = .strength) {
        self.name = name
        self.categoryRaw = category.rawValue
        self.trackingRaw = tracking.rawValue
        self.createdAt = Date()
    }

    var category: ExerciseCategory {
        get { ExerciseCategory(rawValue: categoryRaw) ?? .chest }
        set { categoryRaw = newValue.rawValue }
    }

    var tracking: TrackingMode {
        get { TrackingMode(rawValue: trackingRaw) ?? .strength }
        set { trackingRaw = newValue.rawValue }
    }
}

@Model
final class Workout {
    var date: Date = Date()
    var title: String = ""
    var notes: String = ""
    var durationMinutes: Int?

    @Relationship(deleteRule: .cascade, inverse: \WorkoutEntry.workout)
    var entries: [WorkoutEntry] = []

    init(date: Date = .now, title: String = "", notes: String = "") {
        self.date = date
        self.title = title
        self.notes = notes
    }

    var sortedEntries: [WorkoutEntry] {
        entries.sorted { $0.position < $1.position }
    }

    var displayTitle: String {
        title.trimmingCharacters(in: .whitespaces).isEmpty ? "Workout" : title
    }
}

@Model
final class WorkoutEntry {
    var position: Int = 0
    var note: String = ""
    /// One element per line in the log, e.g. "85 kg 3×6" or a backoff "80 kg × 8".
    var sets: [SetGroup] = []
    var workout: Workout?
    var exercise: Exercise?

    init(position: Int, sets: [SetGroup] = [], note: String = "") {
        self.position = position
        self.sets = sets
        self.note = note
    }
}

/// A group of identical sets: `sets` × (`weight` kg × `reps`), or a timed / distance effort.
struct SetGroup: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var weight: Double?
    var reps: Int?
    var sets: Int = 1
    var seconds: Int?
    var meters: Double?

    /// Same values, new identity — used when copying sets into another workout.
    var copy: SetGroup {
        var c = self
        c.id = UUID()
        return c
    }
}
