import Charts
import SwiftData
import SwiftUI

struct StatsView: View {
    @Query(sort: \Workout.date) private var workouts: [Workout]
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var range: StatsRange = .sixMonths
    @State private var appeared = false

    enum StatsRange: String, CaseIterable, Identifiable {
        case threeMonths = "3M", sixMonths = "6M", year = "1Y", all = "All"
        var id: String { rawValue }

        var weeks: Int? {
            switch self {
            case .threeMonths: return 13
            case .sixMonths: return 26
            case .year: return 52
            case .all: return nil
            }
        }
    }

    /// Number of weeks shown: fixed for 3M/6M/1Y, back to the first workout for All.
    private var weekCount: Int {
        if let weeks = range.weeks { return weeks }
        guard let first = workouts.first?.date else { return 12 }
        let days = Calendar.current.dateComponents([.day], from: first, to: .now).day ?? 0
        return max(days / 7 + 1, 4)
    }

    private var rangeStart: Date {
        let cal = Calendar.current
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        return cal.date(byAdding: .weekOfYear, value: -(weekCount - 1), to: thisWeek) ?? .distantPast
    }

    private var inRange: [Workout] { workouts.filter { $0.date >= rangeStart } }

    var body: some View {
        NavigationStack {
            ScrollView {
                if workouts.isEmpty {
                    ContentUnavailableView(
                        "No data yet",
                        systemImage: "chart.xyaxis.line",
                        description: Text("Log a few workouts and your progress shows up here.")
                    )
                    .padding(.top, 80)
                } else {
                    VStack(spacing: 14) {
                        Picker("Range", selection: $range) {
                            ForEach(StatsRange.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)

                        summary.appearIn(appeared, index: 0)
                        consistency.appearIn(appeared, index: 1).scrollFade()
                        weeklyChart.appearIn(appeared, index: 2).scrollFade()
                        split.appearIn(appeared, index: 3).scrollFade()
                        records.appearIn(appeared, index: 4).scrollFade()
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
                    .animation(.snappy(duration: 0.35), value: range)
                    .sensoryFeedback(.selection, trigger: range)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Progress")
            .appDestinations()
            .onAppear { appeared = true }
        }
    }

    // MARK: Sections

    private var summary: some View {
        let workoutsInRange = inRange
        let volume = workoutsInRange.reduce(0) { $0 + $1.volume }
        let perWeek = Double(workoutsInRange.count) / Double(max(weekCount, 1))
        let streak = Analytics.weekStreak(workouts)
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: columns, spacing: 10) {
            StatTile(title: "Workouts", value: "\(workoutsInRange.count)", detail: "since \(Fmt.shortDay(rangeStart))")
            StatTile(title: "Per week", value: Fmt.number(perWeek), detail: "average")
            StatTile(title: "Streak", value: streak == 1 ? "1 week" : "\(streak) weeks", detail: "with a workout")
            StatTile(title: "Volume", value: Fmt.volume(volume), detail: "kg lifted")
        }
    }

    private var consistency: some View {
        let days = Set(workouts.map { Calendar.current.startOfDay(for: $0.date) })
        return Card(title: "Consistency", trailing: "last \(min(weekCount, 26)) weeks") {
            ActivityHeatmap(days: days, weeks: min(weekCount, 26), appeared: appeared)
        }
    }

    private var weeklyChart: some View {
        let buckets = Analytics.weeklyBuckets(workouts, weeks: weekCount)
        return Card(title: "Workouts per week") {
            Chart(buckets) { bucket in
                BarMark(
                    x: .value("Week", bucket.start, unit: .weekOfYear),
                    y: .value("Workouts", appeared ? bucket.count : 0)
                )
                .foregroundStyle(Color.accentColor.gradient)
                .cornerRadius(3)
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3))
            }
            .chartYScale(domain: 0...max(buckets.map(\.count).max() ?? 1, 1))
            .animation(.spring(response: 0.7, dampingFraction: 0.8).delay(0.15), value: appeared)
            .frame(height: 150)
        }
    }

    private var split: some View {
        let shares = Analytics.categorySplit(inRange)
        let total = max(shares.reduce(0) { $0 + $1.sets }, 1)
        return Card(title: "Training split", trailing: "sets") {
            if shares.isEmpty {
                Text("No workouts in this range.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 10) {
                    ForEach(shares) { share in
                        HStack(spacing: 10) {
                            Text(share.category.title)
                                .font(.subheadline)
                                .frame(width: 80, alignment: .leading)
                            GeometryReader { geo in
                                Capsule()
                                    .fill(share.category.color.gradient)
                                    .frame(width: appeared ? max(6, geo.size.width * CGFloat(share.sets) / CGFloat(total)) : 6)
                                    .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.25), value: appeared)
                            }
                            .frame(height: 8)
                            Text("\(share.sets)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .frame(width: 36, alignment: .trailing)
                        }
                    }
                }
            }
        }
    }

    private var records: some View {
        let top = Array(Analytics.records(exercises).prefix(12))
        return Card(title: "Best lifts", trailing: "by sessions") {
            VStack(spacing: 0) {
                ForEach(top) { record in
                    NavigationLink(value: record.exercise) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(record.exercise.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text("\(record.sessions) sessions · \(Fmt.shortDay(record.date))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(record.set.summary)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .monospacedDigit()
                                if let e1rm = record.set.estimatedOneRepMax {
                                    Text("e1RM \(Fmt.number(e1rm, maxFraction: 0)) kg")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                            }
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                    if record.id != top.last?.id {
                        Divider()
                    }
                }
            }
        }
    }
}

/// GitHub-style grid: one column per week, one square per day.
struct ActivityHeatmap: View {
    let days: Set<Date>
    let weeks: Int
    var appeared = true

    var body: some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let firstWeek = cal.date(byAdding: .weekOfYear, value: -(weeks - 1), to: thisWeek) ?? thisWeek

        HStack(alignment: .top, spacing: 3) {
            ForEach(0..<weeks, id: \.self) { week in
                VStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { weekday in
                        let day = cal.date(byAdding: .day, value: week * 7 + weekday, to: firstWeek) ?? firstWeek
                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                            .fill(color(for: day, today: today))
                            .aspectRatio(1, contentMode: .fit)
                            .scaleEffect(appeared ? 1 : 0.3)
                            .opacity(appeared ? 1 : 0)
                            // ripple in from the left, one week at a time
                            .animation(.spring(response: 0.4, dampingFraction: 0.7).delay(Double(week) * 0.018 + 0.1), value: appeared)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func color(for day: Date, today: Date) -> Color {
        if day > today { return .clear }
        return days.contains(day) ? Color.accentColor : Color(.tertiarySystemFill)
    }
}

#Preview {
    StatsView().modelContainer(PreviewData.container)
}
