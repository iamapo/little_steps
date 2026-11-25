import Foundation
import Shared

extension Date {
    init(epochMillis: Int64) {
        self.init(timeIntervalSince1970: Double(epochMillis) / 1000)
    }

    var epochMillis: Int64 {
        Int64((timeIntervalSince1970 * 1000).rounded())
    }

    /// Local calendar day as days since 1970-01-01 (matches kotlinx LocalDate.toEpochDays()).
    var epochDay: Int64 {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: self)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let midnight = utc.date(from: components) ?? self
        return Int64((midnight.timeIntervalSince1970 / 86_400).rounded(.down))
    }

    /// Local midnight of an epoch day.
    init(epochDay: Int64) {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let utcDate = Date(timeIntervalSince1970: Double(epochDay) * 86_400)
        let components = utc.dateComponents([.year, .month, .day], from: utcDate)
        self = Calendar.current.date(from: components) ?? utcDate
    }
}

extension KotlinInt {
    static func from(_ value: Int?) -> KotlinInt? {
        value.map { KotlinInt(int: Int32($0)) }
    }
}

extension KotlinLong {
    static func from(_ value: Int64?) -> KotlinLong? {
        value.map { KotlinLong(longLong: $0) }
    }
}

extension KotlinDouble {
    static func from(_ value: Double?) -> KotlinDouble? {
        value.map { KotlinDouble(double: $0) }
    }
}

extension Child {
    /// Nil while pregnant.
    var birthDay: Date? {
        birthDateEpochDay.map { Date(epochDay: $0.int64Value) }
    }

    var dueDay: Date? {
        dueDateEpochDay.map { Date(epochDay: $0.int64Value) }
    }

    /// The name may still be empty during pregnancy.
    var displayName: String {
        name.isEmpty ? String(localized: "Unser Baby") : name
    }

    /// True while not born yet or for dates before birth.
    func isPrenatal(at date: Date) -> Bool {
        birthDay.map { date < $0 } ?? true
    }

    /// "SSW 12+3" for dates before birth when the due date is known, otherwise nil.
    func pregnancyWeek(at date: Date) -> String? {
        guard let dueDay, isPrenatal(at: date) else { return nil }
        return Formatting.pregnancyWeek(dueDate: dueDay, at: date)
    }
}

extension Entry: @retroactive Identifiable {}
extension Photo: @retroactive Identifiable {}
