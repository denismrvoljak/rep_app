import SwiftData
import SwiftUI

@main
struct RepApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .fontDesign(.rounded)
        }
        .modelContainer(for: [Workout.self, WorkoutEntry.self, Exercise.self])
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            WorkoutsView()
                .tabItem { Label("Workouts", systemImage: "list.bullet") }
            StatsView()
                .tabItem { Label("Progress", systemImage: "chart.xyaxis.line") }
            ExercisesView()
                .tabItem { Label("Exercises", systemImage: "dumbbell") }
            MoreView()
                .tabItem { Label("More", systemImage: "ellipsis.circle") }
        }
    }
}

#Preview {
    RootView().modelContainer(PreviewData.container)
}
