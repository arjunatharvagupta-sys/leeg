import Foundation

// Mirror of web/src/lib/format.ts — dates travel as ISO strings (the schema
// stores timestamptz and the SDK's encoder can't serialize Date for PostgREST),
// so we parse/format explicitly.

public func parseISO(_ iso: String?) -> Date? {
    guard let iso, !iso.isEmpty else { return nil }
    let withFractional = ISO8601DateFormatter()
    withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let d = withFractional.date(from: iso) { return d }
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    return plain.date(from: iso)
}

/// "Sat, Aug 22 · 3:00 PM" in the viewer's local time, or nil.
public func formatDateTime(_ iso: String?) -> String? {
    guard let d = parseISO(iso) else { return nil }
    let f = DateFormatter()
    f.locale = Locale.current
    f.dateFormat = "EEE, MMM d '·' h:mm a"
    return f.string(from: d)
}

/// "Aug 22" in the viewer's local time, or nil.
public func formatDate(_ iso: String?) -> String? {
    guard let d = parseISO(iso) else { return nil }
    let f = DateFormatter()
    f.locale = Locale.current
    f.dateFormat = "MMM d"
    return f.string(from: d)
}

/// Value for an <input type="datetime-local">-style field (local time), or "" when nil.
public func toLocalInputValue(_ date: Date?) -> String {
    guard let d = date else { return "" }
    let f = DateFormatter()
    f.locale = Locale.current
    f.dateFormat = "yyyy-MM-dd'T'HH:mm"
    return f.string(from: d)
}

/// "yyyy-MM-dd" in the user's local timezone — what the web's date inputs send.
public func dateOnlyString(_ date: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = .current
    f.dateFormat = "yyyy-MM-dd"
    return f.string(from: date)
}

/// ISO8601 with fractional seconds — what PostgREST expects for timestamptz.
public extension Date {
    func isoString() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: self)
    }
}
