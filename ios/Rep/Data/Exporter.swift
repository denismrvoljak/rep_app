import Foundation

/// Markdown / CSV / JSON exports.
enum Exporter {
    // MARK: Markdown

    static func markdown(for workout: Workout) -> String {
        var lines: [String] = []
        lines.append("## \(workout.date.formatted(.dateTime.weekday(.abbreviated).day().month(.wide).year())) — \(workout.displayTitle)")
        if !workout.notes.isEmpty {
            lines.append("")
            lines.append("_\(workout.notes)_")
        }
        lines.append("")
        for entry in workout.sortedEntries {
            var line = "- **\(entry.name)** — \(entry.summary)"
            if !entry.note.isEmpty { line += " _(\(entry.note))_" }
            lines.append(line)
        }
        var stats = ["\(workout.entries.count) exercises", "\(workout.setCount) sets"]
        if workout.volume > 0 { stats.insert("Volume \(Fmt.volume(workout.volume))", at: 0) }
        if let d = workout.durationMinutes { stats.append("\(d) min") }
        lines.append("")
        lines.append(stats.joined(separator: " · "))
        return lines.joined(separator: "\n")
    }

    static func markdown(workouts: [Workout]) -> String {
        let sorted = workouts.sorted { $0.date < $1.date }
        var out = "# Workout log\n\nExported \(Date.now.formatted(date: .abbreviated, time: .omitted)) · \(sorted.count) workouts\n"
        var currentMonth = ""
        for w in sorted {
            let month = w.date.formatted(.dateTime.month(.wide).year())
            if month != currentMonth {
                currentMonth = month
                out += "\n# \(month)\n"
            }
            out += "\n" + markdown(for: w) + "\n"
        }
        return out
    }

    // MARK: CSV (one row per set group)

    static func csv(workouts: [Workout]) -> String {
        var rows = ["date,workout,exercise,category,weight_kg,reps,sets,seconds,meters,volume_kg,note"]
        for w in workouts.sorted(by: { $0.date < $1.date }) {
            for e in w.sortedEntries {
                let groups = e.sets.isEmpty ? [SetGroup()] : e.sets
                for s in groups {
                    rows.append([
                        LogArchiveIO.dayString(from: w.date),
                        w.title,
                        e.name,
                        e.category.rawValue,
                        s.weight.map { Fmt.plain($0) } ?? "",
                        s.reps.map(String.init) ?? "",
                        String(s.setCount),
                        s.seconds.map(String.init) ?? "",
                        s.meters.map { Fmt.plain($0) } ?? "",
                        s.volume > 0 ? Fmt.plain(s.volume) : "",
                        e.note,
                    ].map(csvField).joined(separator: ","))
                }
            }
        }
        return rows.joined(separator: "\n") + "\n"
    }

    private static func csvField(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: Files

    enum Format: String, CaseIterable, Identifiable {
        case markdown, csv, json
        var id: String { rawValue }

        var title: String {
            switch self {
            case .markdown: return "Markdown"
            case .csv: return "Spreadsheet (CSV)"
            case .json: return "Backup (JSON)"
            }
        }

        var fileExtension: String {
            switch self {
            case .markdown: return "md"
            case .csv: return "csv"
            case .json: return "json"
            }
        }

        var symbol: String {
            switch self {
            case .markdown: return "doc.plaintext"
            case .csv: return "tablecells"
            case .json: return "externaldrive"
            }
        }
    }

    static func file(_ format: Format, workouts: [Workout], exercises: [Exercise]) throws -> URL {
        let data: Data
        switch format {
        case .markdown: data = Data(markdown(workouts: workouts).utf8)
        case .csv: data = Data(csv(workouts: workouts).utf8)
        case .json: data = try LogArchiveIO.encode(LogArchiveIO.makeArchive(workouts: workouts, exercises: exercises))
        }
        let name = "workouts-\(LogArchiveIO.dayString(from: .now)).\(format.fileExtension)"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }
}

extension Fmt {
    /// Locale-independent number for machine-readable files: 87.5, 100
    static func plain(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.2f", value)
            .replacingOccurrences(of: #"0+$"#, with: "", options: .regularExpression)
    }
}
