import SwiftData
import SwiftUI

/// Create or edit a workout. Changes save as you type (SwiftData autosave).
struct WorkoutEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Bindable var workout: Workout
    var isNew = false

    @State private var showPicker = false
    @State private var confirmDiscard = false
    @State private var discarded = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Title, e.g. Upper Push", text: $workout.title)
                        .font(.title3.weight(.semibold))
                    DatePicker("Date", selection: $workout.date)
                    HStack {
                        Text("Duration")
                        Spacer()
                        NumberField(unit: "min", value: $workout.durationMinutes.asDouble, allowsDecimals: false)
                    }
                    TextField("How did it feel?", text: $workout.notes, axis: .vertical)
                        .lineLimit(1...6)
                }

                ForEach(workout.sortedEntries) { entry in
                    EntryEditorSection(
                        entry: entry,
                        workout: workout,
                        isFirst: entry.persistentModelID == workout.sortedEntries.first?.persistentModelID,
                        isLast: entry.persistentModelID == workout.sortedEntries.last?.persistentModelID,
                        move: { move(entry, by: $0) },
                        remove: { remove(entry) }
                    )
                }

                Section {
                    Button {
                        showPicker = true
                    } label: {
                        Label("Add exercise", systemImage: "plus.circle.fill")
                            .font(.body.weight(.semibold))
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(isNew ? "New workout" : "Edit workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isNew {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Discard", role: .destructive) {
                            if WorkoutFactory.isBlank(workout) { discard() } else { confirmDiscard = true }
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        hideKeyboard()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { hideKeyboard() }
                }
            }
            .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard workout", role: .destructive) { discard() }
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: workout.entries.count)
            .sheet(isPresented: $showPicker) {
                ExercisePickerView { exercise in
                    WorkoutFactory.add(exercise, to: workout, in: context)
                }
            }
            .onDisappear {
                // An untouched new workout shouldn't clutter the list.
                if isNew, !discarded, WorkoutFactory.isBlank(workout) {
                    context.delete(workout)
                }
            }
        }
    }

    private func discard() {
        discarded = true
        context.delete(workout)
        dismiss()
    }

    private func remove(_ entry: WorkoutEntry) {
        withAnimation { context.delete(entry) }
    }

    private func move(_ entry: WorkoutEntry, by offset: Int) {
        var ordered = workout.sortedEntries
        guard let index = ordered.firstIndex(where: { $0.persistentModelID == entry.persistentModelID }) else { return }
        let target = index + offset
        guard ordered.indices.contains(target) else { return }
        ordered.swapAt(index, target)
        withAnimation {
            for (i, e) in ordered.enumerated() { e.position = i }
        }
    }
}

private struct EntryEditorSection: View {
    @Bindable var entry: WorkoutEntry
    let workout: Workout
    let isFirst: Bool
    let isLast: Bool
    let move: (Int) -> Void
    let remove: () -> Void

    private var previous: WorkoutEntry? {
        guard let exercise = entry.exercise else { return nil }
        return Analytics.previousEntry(for: exercise, before: workout.date, excluding: workout)
    }

    var body: some View {
        Section {
            ForEach($entry.sets) { $set in
                SetEditorRow(set: $set, tracking: entry.tracking)
            }
            .onDelete { entry.sets.remove(atOffsets: $0) }

            HStack {
                Button {
                    var next = entry.sets.last?.copy ?? SetGroup()
                    next.sets = entry.sets.last?.sets ?? 1
                    withAnimation { entry.sets.append(next) }
                } label: {
                    Label("Add set", systemImage: "plus")
                        .font(.subheadline.weight(.medium))
                        .symbolEffect(.bounce, value: entry.sets.count)
                }
                .buttonStyle(.borderless)
                .sensoryFeedback(.increase, trigger: entry.sets.count)
                Spacer()
                TextField("Note", text: $entry.note)
                    .font(.subheadline)
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(.secondary)
            }
        } header: {
            HStack(spacing: 8) {
                CategoryDot(category: entry.category)
                Text(entry.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .textCase(nil)
                Spacer()
                Menu {
                    Button { move(-1) } label: { Label("Move up", systemImage: "arrow.up") }
                        .disabled(isFirst)
                    Button { move(1) } label: { Label("Move down", systemImage: "arrow.down") }
                        .disabled(isLast)
                    if let previous {
                        Button {
                            entry.sets = previous.sets.map(\.copy)
                        } label: {
                            Label("Use last time's sets", systemImage: "arrow.counterclockwise")
                        }
                    }
                    Divider()
                    Button(role: .destructive, action: remove) {
                        Label("Remove exercise", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.body)
                        .padding(.leading, 8)
                }
            }
        } footer: {
            if let previous, let date = previous.workout?.date {
                Text("Last time · \(Fmt.shortDay(date)): \(previous.summary)")
            }
        }
    }
}

private struct SetEditorRow: View {
    @Binding var set: SetGroup
    let tracking: TrackingMode

    private var minutes: Binding<Double?> {
        Binding(
            get: { set.seconds.map { Double($0) / 60 } },
            set: { set.seconds = $0.map { Int(($0 * 60).rounded()) } }
        )
    }

    private var kilometers: Binding<Double?> {
        Binding(
            get: { set.meters.map { $0 / 1000 } },
            set: { set.meters = $0.map { $0 * 1000 } }
        )
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            // Show the fields for this exercise type, plus any field that already has a value.
            if tracking == .strength || set.weight != nil {
                NumberField(unit: "kg", value: $set.weight)
            }
            if tracking == .strength || set.reps != nil {
                NumberField(unit: "reps", value: $set.reps.asDouble, allowsDecimals: false, width: 52)
            }
            if tracking == .time {
                NumberField(unit: "sec", value: $set.seconds.asDouble, allowsDecimals: false)
            } else if tracking == .cardio || set.seconds != nil {
                NumberField(unit: "min", value: minutes)
            }
            if tracking == .cardio || set.meters != nil {
                NumberField(unit: "km", value: kilometers)
            }
            Spacer(minLength: 4)
            Menu {
                Picker("Sets", selection: $set.sets) {
                    ForEach(1...10, id: \.self) { n in
                        Text("\(n) \(n == 1 ? "set" : "sets")").tag(n)
                    }
                }
            } label: {
                VStack(spacing: 1) {
                    Text("×\(set.setCount)")
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(set.setCount)))
                        .animation(.snappy, value: set.setCount)
                        .padding(.vertical, 6)
                        .frame(width: 48)
                        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Text("sets")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.borderless)
            .sensoryFeedback(.selection, trigger: set.sets)
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    WorkoutEditorView(workout: PreviewData.sampleWorkout)
        .modelContainer(PreviewData.container)
}
