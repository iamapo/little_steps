import Foundation
import Shared

enum Formatting {
    static func weight(grams: Int32) -> String {
        Measurement(value: Double(grams) / 1000, unit: UnitMass.kilograms)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...3))))
    }

    static func length(millimetres: Int32) -> String {
        Measurement(value: Double(millimetres) / 10, unit: UnitLength.centimeters)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...1))))
    }

    /// "3 Wochen", "4 Monate", "1 Jahr, 2 Monate" – localized by the system.
    static func age(birth: Date, at date: Date) -> String {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: birth)
        let end = calendar.startOfDay(for: date)
        guard end >= start else {
            return String(localized: "vor der Geburt")
        }
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.maximumUnitCount = 2
        let months = calendar.dateComponents([.month], from: start, to: end).month ?? 0
        if months == 0 {
            let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
            if days == 0 {
                return String(localized: "Geburtstag")
            }
            formatter.allowedUnits = days < 7 ? [.day] : [.weekOfMonth]
        } else {
            formatter.allowedUnits = [.year, .month]
        }
        formatter.calendar = calendar
        return formatter.string(from: start, to: end) ?? ""
    }

    /// Title for a month of life: "1. Lebensmonat" for month index 0.
    static func lifeMonth(_ index: Int32) -> String {
        String(localized: "\(index + 1). Lebensmonat")
    }

    /// Memory book page title: trimesters for negative indices (-3 = "1. Trimester"), else the life month.
    static func memoryBookSection(_ index: Int32) -> String {
        guard index < 0 else { return lifeMonth(index) }
        return String(localized: "\(index - MemoryBookPage.companion.FIRST_TRIMESTER + 1). Trimester")
    }

    /// Diary section title; nil = entries before birth.
    static func section(lifeMonth: KotlinInt?) -> String {
        lifeMonth.map { Self.lifeMonth($0.int32Value) } ?? String(localized: "Schwangerschaft")
    }

    /// Completed weeks + days since the first day of the last period (due date − 280 days), e.g. "SSW 12+3".
    static func pregnancyWeek(dueDate: Date, at date: Date) -> String {
        let calendar = Calendar.current
        let days = (calendar.dateComponents([.day], from: calendar.startOfDay(for: dueDate), to: calendar.startOfDay(for: date)).day ?? 0) + 280
        return String(localized: "SSW \(days / 7)+\(days % 7)")
    }
}
