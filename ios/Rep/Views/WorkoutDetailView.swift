import SwiftData
import SwiftUI
import UIKit

struct WorkoutDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Workout.date) private var allWorkouts: [Workout]
    let workout: Workout

    @State private var editing = false
    @State private var repeated: Workout?
    @State private var confirmDelete = false
    @State private var appeared = false

    private var prCount: Int { workout.entries.filter(Analytics.isWeightPR).count }

    private var comparison: (previous: Workout, change: Double)? {
        guard let prev = Analytics.previousSimilar(to: workout, in: allWorkouts),
              prev.volume > 0, workout.volume > 0 else { return nil }
        return (prev, workout.volume / prev.volume - 1)
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(workout.date.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(workout.displayTitle)
                        .font(.largeTitle.weight(.bold))
                    if !workout.notes.isEmpty {
                        Text(workout.notes)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .padding(.top, 2)
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 8, trailing: 4))

                statsGrid
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }

            if let comparison {
                Section {
                    NavigationLink(value: comparison.previous) {
                        HStack {
                            Image(systemName: comparison.change >= 0 ? "arrow.up.right" : "arrow.down.right")
                                .foregroundStyle(comparison.change >= 0 ? Color.green : Color.orange)
                            Text("\(Fmt.percent(comparison.change)) volume vs \(Fmt.shortDay(comparison.previous.date))")
                            Spacer()
                            Text(Fmt.volume(comparison.previous.volume))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        .font(.subheadline)
                    }
                } header: {
                    Text("Last \(workout.displayTitle)")
                }
            }

            ForEach(workout.sortedEntries) { entry in
                Section {
                    entryHeader(entry)
                    ForEach(entry.sets) { set in
                        HStack {
                            Text(set.summary)
                                .monospacedDigit()
                            Spacer()
                            if let e1rm = set.estimatedOneRepMax, entry.tracking == .strength {
                                Text("e1RM \(Fmt.number(e1rm, maxFraction: 0))")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                    .monospacedDigit()
                            }
                        }
                    }
                    if !entry.note.isEmpty {
                        Text(entry.note)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                Button {
                    repeated = WorkoutFactory.repeatWorkout(workout, in: context)
                } label: {
                    Label("Repeat this workout", systemImage: "arrow.counterclockwise")
                        .font(.body.weight(.semibold))
                }
            } footer: {
                Text("Starts a new workout today with the same exercises and weights.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { appeared = true }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                ShareLink(item: Exporter.markdown(for: workout)) {
                    Image(systemName: "square.and.arrow.up")
                }
                Menu {
                    Button { editing = true } label: { Label("Edit", systemImage: "pencil") }
                    Button {
                        repeated = WorkoutFactory.repeatWorkout(workout, in: context)
                    } label: {
                        Label("Repeat", systemImage: "arrow.counterclockwise")
                    }
                    Button {
                        UIPasteboard.general.string = Exporter.markdown(for: workout)
                    } label: {
                        Label("Copy as Markdown", systemImage: "doc.on.doc")
                    }
                    Divider()
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Delete", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $editing) {
            WorkoutEditorView(workout: workout)
        }
        .sheet(item: $repeated) { w in
            WorkoutEditorView(workout: w, isNew: true)
        }
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete workout", role: .destructive) {
                dismiss()
                // Delete after the pop animation so the screen never renders a deleted object.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    context.delete(workout)
                }
            }
        }
    }

    private var statsGrid: some View {
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: columns, spacing: 10) {
            StatTile(title: "Volume", value: workout.volume > 0 ? Fmt.volume(workout.volume) : "—")
                .appearIn(appeared, index: 0)
            StatTile(title: "Sets", value: "\(workout.setCount)", detail: workout.totalReps > 0 ? "\(workout.totalReps) reps" : nil)
                .appearIn(appeared, index: 1)
            StatTile(title: "Exercises", value: "\(workout.entries.count)")
                .appearIn(appeared, index: 2)
            Group {
                if let minutes = workout.durationMinutes {
                    StatTile(title: "Duration", value: "\(minutes) min")
                } else {
                    StatTile(title: "Records", value: prCount > 0 ? "\(prCount) PR" : "—")
                }
            }
            .appearIn(appeared, index: 3)
        }
    }

    @ViewBuilder
    private func entryHeader(_ entry: WorkoutEntry) -> some View {
        let label = HStack(spacing: 8) {
            CategoryDot(category: entry.category)
            Text(entry.name).font(.headline)
            if Analytics.isWeightPR(entry) { PRBadge() }
            Spacer()
            if entry.volume > 0 {
                Text(Fmt.volume(entry.volume))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        if let exercise = entry.exercise {
            NavigationLink(value: exercise) { label }
        } else {
            label
        }
    }
}

#Preview {
    NavigationStack {
        WorkoutDetailView(workout: PreviewData.sampleWorkout)
            .appDestinations()
    }
    .modelContainer(PreviewData.container)
}
