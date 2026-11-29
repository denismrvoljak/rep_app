import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct MoreView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Workout.date) private var workouts: [Workout]
    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    @State private var shared: SharedFile?
    @State private var importing = false
    @State private var confirmReset = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(Exporter.Format.allCases) { format in
                        Button {
                            export(format)
                        } label: {
                            Label(format.title, systemImage: format.symbol)
                        }
                        .disabled(workouts.isEmpty)
                    }
                } header: {
                    Text("Export")
                } footer: {
                    Text("Markdown reads like your notes. CSV opens in Numbers or Excel. The JSON backup can be imported back into the app.")
                }

                Section {
                    Button {
                        importing = true
                    } label: {
                        Label("Import backup (JSON)", systemImage: "square.and.arrow.down")
                    }
                    Button {
                        loadSeed()
                    } label: {
                        Label("Load my 2026 log", systemImage: "text.book.closed")
                    }
                } header: {
                    Text("Import")
                } footer: {
                    Text("Imports only add workouts. Anything already in the app (same day and title) is skipped.")
                }

                Section {
                    LabeledContent("Workouts", value: "\(workouts.count)")
                    LabeledContent("Exercises", value: "\(exercises.count)")
                    if let first = workouts.first?.date {
                        LabeledContent("Logging since", value: Fmt.shortDay(first) + " " + first.formatted(.dateTime.year()))
                    }
                    LabeledContent("Total volume", value: Fmt.volume(workouts.reduce(0) { $0 + $1.volume }))
                }

                Section {
                    Button("Delete all data", role: .destructive) { confirmReset = true }
                        .disabled(workouts.isEmpty && exercises.isEmpty)
                } footer: {
                    Text("Data lives only on this iPhone. Export a backup now and then.")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("More")
            .sheet(item: $shared) { file in
                ActivityView(items: [file.url])
                    .presentationDetents([.medium, .large])
                    .ignoresSafeArea()
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                handleImport(result)
            }
            .confirmationDialog("Delete every workout and exercise?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Delete everything", role: .destructive) {
                    do {
                        try LogArchiveIO.deleteEverything(in: context)
                    } catch {
                        message = error.localizedDescription
                    }
                }
            } message: {
                Text("This can't be undone.")
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK") { message = nil }
            }
        }
    }

    private func export(_ format: Exporter.Format) {
        do {
            shared = SharedFile(url: try Exporter.file(format, workouts: workouts, exercises: exercises))
        } catch {
            message = "Export failed: \(error.localizedDescription)"
        }
    }

    private func loadSeed() {
        do {
            let added = try LogArchiveIO.importArchive(LogArchiveIO.bundledSeed(), into: context)
            message = added == 0 ? "Your 2026 log is already loaded." : "Added \(added) workouts from your 2026 log."
        } catch {
            message = error.localizedDescription
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let archive = try LogArchiveIO.decode(Data(contentsOf: url))
            let added = try LogArchiveIO.importArchive(archive, into: context)
            message = "Imported \(added) workouts."
        } catch {
            message = "Import failed: \(error.localizedDescription)"
        }
    }
}

#Preview {
    MoreView().modelContainer(PreviewData.container)
}
