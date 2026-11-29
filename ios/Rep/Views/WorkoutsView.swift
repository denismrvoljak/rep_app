import SwiftData
import SwiftUI

struct WorkoutsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]

    @State private var editing: Workout?
    @State private var search = ""
    @State private var importError: String?
    @State private var created = 0

    var body: some View {
        NavigationStack {
            Group {
                if workouts.isEmpty {
                    emptyState
                } else {
                    list
                }
            }
            .navigationTitle("Workouts")
            .toolbar {
                ToolbarItem(placement: .primaryAction) { newMenu }
            }
            .appDestinations()
            .onChange(of: editing) { _, new in if new != nil { created += 1 } }
            .sensoryFeedback(.success, trigger: created)
            .sheet(item: $editing) { workout in
                WorkoutEditorView(workout: workout, isNew: true)
            }
            .alert("Couldn't load the log", isPresented: Binding(
                get: { importError != nil },
                set: { if !$0 { importError = nil } }
            )) {
                Button("OK") { importError = nil }
            } message: {
                Text(importError ?? "")
            }
        }
    }

    // MARK: List

    private var filtered: [Workout] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return workouts }
        return workouts.filter { w in
            w.title.lowercased().contains(q)
                || w.notes.lowercased().contains(q)
                || w.entries.contains { $0.name.lowercased().contains(q) }
        }
    }

    private struct MonthSection: Identifiable {
        let month: Date
        let workouts: [Workout]
        var id: Date { month }
    }

    private var sections: [MonthSection] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: filtered) { cal.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
        return grouped
            .map { MonthSection(month: $0.key, workouts: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.month > $1.month }
    }

    private var list: some View {
        List {
            ForEach(sections) { section in
                Section {
                    ForEach(section.workouts) { workout in
                        NavigationLink(value: workout) {
                            WorkoutRow(workout: workout)
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                editing = WorkoutFactory.repeatWorkout(workout, in: context)
                            } label: {
                                Label("Repeat", systemImage: "arrow.counterclockwise")
                            }
                            .tint(.accentColor)
                        }
                    }
                    .onDelete { offsets in
                        for i in offsets { context.delete(section.workouts[i]) }
                    }
                } header: {
                    HStack {
                        Text(section.month.formatted(.dateTime.month(.wide).year()))
                        Spacer()
                        Text("\(section.workouts.count)")
                            .monospacedDigit()
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .searchable(text: $search, prompt: "Search workouts or exercises")
        .overlay {
            if filtered.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
    }

    // MARK: New workout

    /// Most recent workout for each distinct title — the ones worth repeating.
    private var templates: [Workout] {
        var seen = Set<String>()
        var result: [Workout] = []
        for w in workouts {
            let key = w.title.lowercased()
            guard !key.isEmpty, !w.entries.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            result.append(w)
            if result.count == 6 { break }
        }
        return result
    }

    private var newMenu: some View {
        Menu {
            Button {
                editing = WorkoutFactory.newWorkout(in: context)
            } label: {
                Label("Empty workout", systemImage: "square.and.pencil")
            }
            if !templates.isEmpty {
                Section("Repeat a recent workout") {
                    ForEach(templates) { w in
                        Button {
                            editing = WorkoutFactory.repeatWorkout(w, in: context)
                        } label: {
                            Text(w.displayTitle)
                            Text("\(Fmt.shortDay(w.date)) · \(w.entries.count) exercises")
                        }
                    }
                }
            }
        } label: {
            Image(systemName: "plus.circle.fill")
                .font(.title2)
                .symbolRenderingMode(.hierarchical)
                .symbolEffect(.bounce, value: created)
        } primaryAction: {
            editing = WorkoutFactory.newWorkout(in: context)
        }
        .accessibilityLabel("New workout")
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No workouts yet", systemImage: "figure.strengthtraining.traditional")
        } description: {
            Text("Log your first workout, or load your 2026 notes to start with your history.")
        } actions: {
            Button("New workout") {
                editing = WorkoutFactory.newWorkout(in: context)
            }
            .buttonStyle(.borderedProminent)
            Button("Load my 2026 log") {
                do {
                    try LogArchiveIO.importArchive(LogArchiveIO.bundledSeed(), into: context)
                } catch {
                    importError = error.localizedDescription
                }
            }
        }
    }
}

struct WorkoutRow: View {
    let workout: Workout

    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(workout.date.formatted(.dateTime.day()))
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                Text(workout.date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .frame(width: 40)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(workout.displayTitle)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if workout.volume > 0 {
                        Text(Fmt.volume(workout.volume))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                Text(workout.exerciseNames.isEmpty ? "No exercises" : workout.exerciseNames)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    ForEach(workout.categories) { CategoryDot(category: $0) }
                }
                .padding(.top, 1)
            }
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    WorkoutsView().modelContainer(PreviewData.container)
}
