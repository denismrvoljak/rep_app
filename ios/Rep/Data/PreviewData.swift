import Foundation
import SwiftData

/// In-memory store filled with the bundled 2026 log, for SwiftUI previews.
@MainActor
enum PreviewData {
    static let container: ModelContainer = {
        let config = ModelConfiguration(isStoredInMemoryOnly: true)
        do {
            let container = try ModelContainer(for: Workout.self, WorkoutEntry.self, Exercise.self, configurations: config)
            if let seed = try? LogArchiveIO.bundledSeed() {
                try LogArchiveIO.importArchive(seed, into: container.mainContext)
            }
            return container
        } catch {
            fatalError("Preview container failed: \(error)")
        }
    }()

    static var sampleWorkout: Workout {
        let descriptor = FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        return (try? container.mainContext.fetch(descriptor).first) ?? Workout(title: "Upper Push")
    }
}
