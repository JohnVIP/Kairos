import Foundation

enum FeedBackoff {
    static func retryDate(from header: String?, now: Date = Date()) -> Date? {
        guard let header else { return nil }
        let trimmed = header.trimmingCharacters(in: .whitespacesAndNewlines)
        if let seconds = TimeInterval(trimmed), seconds >= 0 {
            return now.addingTimeInterval(seconds)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: trimmed)
    }

    static func delay(failureCount: Int) -> TimeInterval {
        let exponent = max(0, failureCount - 1)
        return min(3600, 30 * pow(2, Double(exponent)))
    }
}
