import Foundation

/// Date calendaire du contrat (`YYYY-MM-DD`), sans heure ni fuseau.
///
/// Les dates au jour (`startDate`, `endDate`, `newEndDate`) ne passent pas par
/// `APIClient.decoder`, qui attend un horodatage ISO 8601 : ce type s'encode et se
/// décode lui-même en `YYYY-MM-DD`. Calendrier grégorien, en UTC comme l'API.
public struct LocalDay: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Calendrier grégorien en UTC, celui de l'API (« aujourd'hui » s'entend en UTC).
    public static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// `nil` si la date n'existe pas (ex. 2026-02-30).
    public init?(year: Int, month: Int, day: Int) {
        guard (1...12).contains(month), (1...31).contains(day) else { return nil }
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = Self.utcCalendar.date(from: components) else { return nil }
        let check = Self.utcCalendar.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    /// Lit `YYYY-MM-DD` ; `nil` si le format ou la date est invalide.
    public init?(string: String) {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ part in part.allSatisfy { character in character.isASCII && character.isNumber } }),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2])
        else { return nil }
        self.init(year: year, month: month, day: day)
    }

    /// Calendrier grégorien dans le fuseau donné (les jours du contrat sont grégoriens,
    /// quel que soit le calendrier choisi par l'utilisateur).
    public static func gregorianCalendar(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Jour UTC de l'instant donné.
    public init(date: Date) {
        self.init(date: date, timeZone: TimeZone(identifier: "UTC")!)
    }

    /// Jour de l'instant donné dans un fuseau (ex. le jour choisi dans un `DatePicker`).
    public init(date: Date, timeZone: TimeZone) {
        let components = Self.gregorianCalendar(in: timeZone).dateComponents([.year, .month, .day], from: date)
        self.year = components.year!
        self.month = components.month!
        self.day = components.day!
    }

    /// Aujourd'hui en UTC.
    public static func today(now: Date = Date()) -> LocalDay {
        LocalDay(date: now)
    }

    /// Minuit UTC de ce jour.
    public var date: Date {
        Self.utcCalendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    /// Minuit de ce jour dans un fuseau (ex. pour un `DatePicker`).
    public func date(in timeZone: TimeZone) -> Date? {
        Self.gregorianCalendar(in: timeZone).date(from: DateComponents(year: year, month: month, day: day))
    }

    /// Nombre de jours de ce jour jusqu'à `other` (négatif si `other` est avant).
    public func days(until other: LocalDay) -> Int {
        Self.utcCalendar.dateComponents([.day], from: date, to: other.date).day ?? 0
    }

    /// Ce jour décalé de `days` jours (négatif pour reculer).
    public func adding(days: Int) -> LocalDay {
        LocalDay(date: Self.utcCalendar.date(byAdding: .day, value: days, to: date)!)
    }

    /// `YYYY-MM-DD`.
    public var description: String {
        "\(Self.padded(year, to: 4))-\(Self.padded(month, to: 2))-\(Self.padded(day, to: 2))"
    }

    private static func padded(_ value: Int, to width: Int) -> String {
        let digits = String(value)
        return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }

    public static func < (lhs: LocalDay, rhs: LocalDay) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        guard let value = LocalDay(string: raw) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Date YYYY-MM-DD invalide : \(raw)")
        }
        self = value
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}
