import Charts
import SwiftData
import SwiftUI

// MARK: - Library

struct ExercisesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var creating = false

    private var filtered: [Exercise] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? exercises : exercises.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(ExerciseCategory.allCases) { category in
                    let items = filtered.filter { $0.category == category }
                    if !items.isEmpty {
                        Section {
                            ForEach(items) { exercise in
                                NavigationLink(value: exercise) {
                                    ExerciseRow(exercise: exercise)
                                }
                                .deleteDisabled(!exercise.entries.isEmpty)
                            }
                            .onDelete { offsets in
                                for i in offsets where items[i].entries.isEmpty { context.delete(items[i]) }
                            }
                        } header: {
                            HStack(spacing: 6) {
                                CategoryDot(category: category)
                                Text(category.title)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $search, prompt: "Search exercises")
            .overlay {
                if exercises.isEmpty {
                    ContentUnavailableView("No exercises", systemImage: "dumbbell",
                                           description: Text("Exercises you add to workouts appear here."))
                } else if filtered.isEmpty {
                    ContentUnavailableView.search(text: search)
                }
            }
            .navigationTitle("Exercises")
            .toolbar {
                Button { creating = true } label: { Image(systemName: "plus") }
            }
            .sheet(isPresented: $creating) {
                ExerciseFormView(exercise: nil)
            }
            .appDestinations()
        }
    }
}

private struct ExerciseRow: View {
    let exercise: Exercise

    var body: some View {
        let sessions = exercise.entries.filter { $0.workout != nil }
        VStack(alignment: .leading, spacing: 2) {
            Text(exercise.name)
            Group {
                if sessions.isEmpty {
                    Text("Not done yet")
                } else if let best = sessions.compactMap(\.bestWeight).max(), exercise.tracking == .strength {
                    Text("\(sessions.count) sessions · best \(Fmt.weight(best))")
                } else {
                    Text("\(sessions.count) sessions")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Detail & progress chart

struct ExerciseDetailView: View {
    let exercise: Exercise
    @State private var metric: Metric = .topWeight
    @State private var editing = false
    @State private var reveal: CGFloat = 0

    enum Metric: String, CaseIterable, Identifiable {
        case topWeight = "Top weight", e1rm = "Est. 1RM", volume = "Volume", duration = "Time", distance = "Distance"
        var id: String { rawValue }

        static func available(for tracking: TrackingMode) -> [Metric] {
            switch tracking {
            case .strength: return [.topWeight, .e1rm, .volume]
            case .time: return [.duration]
            case .cardio: return [.distance, .duration]
            }
        }

        func value(_ entry: WorkoutEntry) -> Double? {
            switch self {
            case .topWeight: return entry.bestWeight
            case .e1rm: return entry.bestE1RM
            case .volume: return entry.volume > 0 ? entry.volume : nil
            case .duration: return entry.longestSeconds.map { Double($0) }
            case .distance: return entry.totalMeters.map { $0 / 1000 }
            }
        }

        var unit: String {
            switch self {
            case .topWeight, .e1rm, .volume: return "kg"
            case .duration: return "s"
            case .distance: return "km"
            }
        }
    }

    private struct Point: Identifiable {
        let id = UUID()
        let date: Date
        let value: Double
    }

    private var history: [WorkoutEntry] { Analytics.history(of: exercise) }

    private var metrics: [Metric] { Metric.available(for: exercise.tracking) }

    private var activeMetric: Metric { metrics.contains(metric) ? metric : (metrics.first ?? .topWeight) }

    private var points: [Point] {
        history.compactMap { entry in
            guard let date = entry.workout?.date, let v = activeMetric.value(entry) else { return nil }
            return Point(date: date, value: v)
        }
    }

    var body: some View {
        let history = self.history
        List {
            Section {
                statsGrid(history)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }

            if points.count >= 2 {
                Section {
                    if metrics.count > 1 {
                        Picker("Metric", selection: $metric) {
                            ForEach(metrics) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    chart
                }
            }

            Section("History") {
                if history.isEmpty {
                    Text("No sessions yet.").foregroundStyle(.secondary)
                }
                ForEach(history.reversed()) { entry in
                    if let workout = entry.workout {
                        NavigationLink(value: workout) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack {
                                    Text(Fmt.day(workout.date)).font(.subheadline.weight(.medium))
                                    if Analytics.isWeightPR(entry) { PRBadge() }
                                    Spacer()
                                    Text(workout.displayTitle).font(.caption).foregroundStyle(.secondary)
                                }
                                Text(entry.summary)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                if !entry.note.isEmpty {
                                    Text(entry.note).font(.caption).foregroundStyle(.tertiary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(exercise.name)
        .toolbar {
            Button("Edit") { editing = true }
        }
        .sheet(isPresented: $editing) {
            ExerciseFormView(exercise: exercise)
        }
    }

    private var chart: some View {
        Chart(points) { p in
            LineMark(x: .value("Date", p.date), y: .value(activeMetric.rawValue, p.value))
                .interpolationMethod(.monotone)
                .foregroundStyle(Color.accentColor)
            PointMark(x: .value("Date", p.date), y: .value(activeMetric.rawValue, p.value))
                .symbolSize(24)
                .foregroundStyle(Color.accentColor)
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text("\(Fmt.number(v)) \(activeMetric.unit)")
                    }
                }
            }
        }
        .frame(height: 200)
        // Draw the line in from left to right on appear and on every metric switch.
        .mask(alignment: .leading) {
            GeometryReader { geo in
                Rectangle().frame(width: geo.size.width * reveal)
            }
        }
        .padding(.vertical, 8)
        .onAppear { drawIn() }
        .onChange(of: metric) { _, _ in drawIn() }
        .sensoryFeedback(.selection, trigger: metric)
    }

    private func drawIn() {
        reveal = 0
        withAnimation(.easeOut(duration: 0.9)) { reveal = 1 }
    }

    private func statsGrid(_ history: [WorkoutEntry]) -> some View {
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        let last = history.last
        let best = history.compactMap(\.bestWeight).max()
        let e1rm = history.compactMap(\.bestE1RM).max()
        let longest = history.compactMap(\.longestSeconds).max()
        let farthest = history.compactMap(\.totalMeters).max()
        return LazyVGrid(columns: columns, spacing: 10) {
            switch exercise.tracking {
            case .strength:
                StatTile(title: "Best", value: best.map { Fmt.weight($0) } ?? "—")
                StatTile(title: "Est. 1RM", value: e1rm.map { Fmt.weight($0.rounded()) } ?? "—")
            case .time:
                StatTile(title: "Longest", value: longest.map { Fmt.duration($0) } ?? "—")
                StatTile(title: "Category", value: exercise.category.title)
            case .cardio:
                StatTile(title: "Farthest", value: farthest.map { Fmt.distance($0) } ?? "—")
                StatTile(title: "Category", value: exercise.category.title)
            }
            StatTile(title: "Sessions", value: "\(history.count)")
            StatTile(title: "Last", value: last?.workout.map { Fmt.shortDay($0.date) } ?? "—",
                     detail: last.map(\.summary))
        }
    }
}

// MARK: - Create / edit

struct ExerciseFormView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var all: [Exercise]

    let exercise: Exercise?
    var initialName = ""
    var onSave: ((Exercise) -> Void)?

    @State private var name = ""
    @State private var category: ExerciseCategory = .chest
    @State private var tracking: TrackingMode = .strength
    @State private var loaded = false

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    private var isDuplicate: Bool {
        all.contains { $0.name.lowercased() == trimmed.lowercased() && $0.persistentModelID != exercise?.persistentModelID }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .textInputAutocapitalization(.words)
                } footer: {
                    if isDuplicate { Text("An exercise with this name already exists.").foregroundStyle(.red) }
                }
                Section {
                    Picker("Category", selection: $category) {
                        ForEach(ExerciseCategory.allCases) { c in
                            Text(c.title).tag(c)
                        }
                    }
                    Picker("Track", selection: $tracking) {
                        ForEach(TrackingMode.allCases) { Text($0.title).tag($0) }
                    }
                }
            }
            .navigationTitle(exercise == nil ? "New exercise" : "Edit exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(trimmed.isEmpty || isDuplicate)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let exercise {
                    name = exercise.name
                    category = exercise.category
                    tracking = exercise.tracking
                } else {
                    name = initialName
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let target: Exercise
        if let exercise {
            exercise.name = trimmed
            exercise.category = category
            exercise.tracking = tracking
            target = exercise
        } else {
            target = Exercise(name: trimmed, category: category, tracking: tracking)
            context.insert(target)
        }
        onSave?(target)
        dismiss()
    }
}

// MARK: - Picker used while logging

struct ExercisePickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var creating = false
    let onPick: (Exercise) -> Void

    private var filtered: [Exercise] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? exercises : exercises.filter { $0.name.lowercased().contains(q) }
    }

    /// Recently used exercises, most recent first.
    private var recent: [Exercise] {
        exercises
            .compactMap { ex -> (Exercise, Date)? in
                guard let d = ex.entries.compactMap({ $0.workout?.date }).max() else { return nil }
                return (ex, d)
            }
            .sorted { $0.1 > $1.1 }
            .prefix(8)
            .map { $0.0 }
    }

    private var exactMatch: Bool {
        exercises.contains { $0.name.lowercased() == search.trimmingCharacters(in: .whitespaces).lowercased() }
    }

    var body: some View {
        NavigationStack {
            List {
                if !search.trimmingCharacters(in: .whitespaces).isEmpty && !exactMatch {
                    Section {
                        Button {
                            creating = true
                        } label: {
                            Label("Create “\(search.trimmingCharacters(in: .whitespaces))”", systemImage: "plus.circle")
                        }
                    }
                }
                if search.isEmpty && !recent.isEmpty {
                    Section("Recent") {
                        ForEach(recent) { row($0) }
                    }
                }
                ForEach(ExerciseCategory.allCases) { category in
                    let items = filtered.filter { $0.category == category }
                    if !items.isEmpty {
                        Section(category.title) {
                            ForEach(items) { row($0) }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find or create")
            .navigationTitle("Add exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { creating = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $creating) {
                ExerciseFormView(exercise: nil, initialName: search.trimmingCharacters(in: .whitespaces)) { exercise in
                    onPick(exercise)
                    dismiss()
                }
            }
        }
    }

    private func row(_ exercise: Exercise) -> some View {
        Button {
            onPick(exercise)
            dismiss()
        } label: {
            HStack {
                CategoryDot(category: exercise.category)
                Text(exercise.name).foregroundStyle(.primary)
                Spacer()
                if let last = Analytics.history(of: exercise).last {
                    Text(last.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

#Preview("Library") {
    ExercisesView().modelContainer(PreviewData.container)
}
