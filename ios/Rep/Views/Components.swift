import SwiftUI
import UIKit

extension ExerciseCategory {
    var color: Color {
        switch self {
        case .chest: return .red
        case .back: return .blue
        case .shoulders: return .orange
        case .arms: return .purple
        case .legs: return .green
        case .core: return .yellow
        case .cardio: return .pink
        case .mobility: return .teal
        }
    }
}

struct CategoryDot: View {
    let category: ExerciseCategory
    var size: CGFloat = 7

    var body: some View {
        Circle().fill(category.color.gradient).frame(width: size, height: size)
    }
}

/// Small label + big number.
struct StatTile: View {
    let title: String
    let value: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Rounded white/black card used on the Progress screen.
struct Card<Content: View>: View {
    let title: String
    var trailing: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                if let trailing {
                    Text(trailing).font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

struct PRBadge: View {
    @State private var popped = false

    var body: some View {
        Text("PR")
            .font(.caption2.weight(.heavy))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .foregroundStyle(.white)
            .background(Color.accentColor.gradient, in: Capsule())
            .shadow(color: Color.accentColor.opacity(0.45), radius: popped ? 4 : 0)
            .scaleEffect(popped ? 1 : 0.6)
            .onAppear {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.55).delay(0.15)) { popped = true }
            }
    }
}

/// Springy press feedback for tappable cards and rows.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension View {
    /// Cards ease in slightly as they scroll on and off screen.
    func scrollFade() -> some View {
        scrollTransition(.interactive, axis: .vertical) { content, phase in
            content
                .opacity(phase.isIdentity ? 1 : 0.5)
                .scaleEffect(phase.isIdentity ? 1 : 0.96)
                .blur(radius: phase.isIdentity ? 0 : 1.5)
        }
    }

    /// Fades and lifts a view in when it first appears; `index` staggers lists.
    func appearIn(_ appeared: Bool, index: Int = 0) -> some View {
        opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 12)
            .animation(.spring(response: 0.5, dampingFraction: 0.85).delay(Double(index) * 0.05), value: appeared)
    }
}

/// Text field for numbers that writes through on every keystroke (so "Done" never loses a value).
struct NumberField: View {
    let unit: String
    @Binding var value: Double?
    var allowsDecimals = true
    var width: CGFloat = 64

    @State private var text = ""

    var body: some View {
        VStack(spacing: 1) {
            TextField("–", text: $text)
                .keyboardType(allowsDecimals ? .decimalPad : .numberPad)
                .multilineTextAlignment(.center)
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .padding(.vertical, 6)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(unit)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(width: width)
        .onAppear { text = Self.format(value) }
        .onChange(of: text) { _, newValue in
            let parsed = Self.parse(newValue)
            if parsed != value { value = parsed }
        }
    }

    static func format(_ value: Double?) -> String {
        guard let value else { return "" }
        return value == value.rounded() ? String(Int(value)) : Fmt.plain(value)
    }

    static func parse(_ text: String) -> Double? {
        let cleaned = text.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        return Double(cleaned)
    }
}

extension Binding where Value == Int? {
    /// Lets an `Int?` drive a `NumberField`.
    var asDouble: Binding<Double?> {
        Binding<Double?>(
            get: { self.wrappedValue.map { Double($0) } },
            set: { newValue in self.wrappedValue = newValue.map { Int($0.rounded()) } }
        )
    }
}

/// Wraps the system share sheet so files can be saved to Files, AirDropped, etc.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

extension View {
    /// Navigation targets shared by every tab.
    func appDestinations() -> some View {
        self
            .navigationDestination(for: Workout.self) { WorkoutDetailView(workout: $0) }
            .navigationDestination(for: Exercise.self) { ExerciseDetailView(exercise: $0) }
    }
}
