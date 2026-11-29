import Foundation

enum Fmt {
    static func number(_ value: Double, maxFraction: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(0...maxFraction)))
    }

    static func weight(_ kg: Double) -> String { "\(number(kg, maxFraction: 2)) kg" }

    /// 2,340 kg / 12.4 t
    static func volume(_ kg: Double) -> String {
        kg >= 10_000 ? "\(number(kg / 1000)) t" : "\(Int(kg.rounded()).formatted()) kg"
    }

    static func duration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) s" }
        let m = seconds / 60, s = seconds % 60
        return s == 0 ? "\(m) min" : String(format: "%d:%02d min", m, s)
    }

    static func distance(_ meters: Double) -> String {
        meters >= 1000 ? "\(number(meters / 1000, maxFraction: 2)) km" : "\(Int(meters.rounded())) m"
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    static func shortDay(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated))
    }

    static func percent(_ change: Double) -> String {
        let p = Int((change * 100).rounded())
        return p > 0 ? "+\(p)%" : "\(p)%"
    }
}
