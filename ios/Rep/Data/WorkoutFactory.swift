import Foundation
import SwiftData

enum WorkoutFactory {
    static func newWorkout(in context: ModelContext) -> Workout {
        let workout = Workout(date: .now)
        context.insert(workout)
        return workout
    }

    /// Copies a past workout to today: same title, exercises and weights, ready to adjust.
    static func repeatWorkout(_ source: Workout, in context: ModelContext) -> Workout {
        let workout = Workout(date: .now, title: source.title)
        context.insert(workout)
        for (index, old) in source.sortedEntries.enumerated() {
            let entry = WorkoutEntry(position: index, sets: old.sets.map(\.copy))
            context.insert(entry)
            entry.workout = workout
            entry.exercise = old.exercise
        }
        return workout
    }

    /// Adds an exercise to a workout, pre-filled with what was done last time.
    @discardableResult
    static func add(_ exercise: Exercise, to workout: Workout, in context: ModelContext) -> WorkoutEntry {
        let position = (workout.entries.map(\.position).max() ?? -1) + 1
        let previous = Analytics.previousEntry(for: exercise, before: workout.date, excluding: workout)
        let sets = previous?.sets.map(\.copy) ?? [SetGroup()]
        let entry = WorkoutEntry(position: position, sets: sets.isEmpty ? [SetGroup()] : sets)
        context.insert(entry)
        entry.workout = workout
        entry.exercise = exercise
        return entry
    }

    static func isBlank(_ workout: Workout) -> Bool {
        workout.entries.isEmpty
            && workout.title.trimmingCharacters(in: .whitespaces).isEmpty
            && workout.notes.trimmingCharacters(in: .whitespaces).isEmpty
    }
}
