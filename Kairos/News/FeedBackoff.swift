import Foundation

enum FeedBackoff {
    static func shortRetryText(_ date: Date, now: Date = Date()) -> String {
        let formatter = DateFormatter()
        let delta = date.timeIntervalSince(now)
        if delta < 60 {
            formatter.dateFormat = "HH:mm:ss"
        } else if Calendar.kairos.isDate(date, inSameDayAs: now) {
            formatter.dateFormat = "HH:mm"
        } else {
            formatter.dateFormat = "M月d日 HH:mm"
        }
        return formatter.string(from: date)
    }

    static func updateStatus(lastSuccess: Date?, retryAt: Date, partialRetryAt: Date? = nil, now: Date = Date()) -> String? {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日 HH:mm"
        var lines: [String] = []
        if let lastSuccess {
            lines.append("上次成功 · " + formatter.string(from: lastSuccess))
        }
        if retryAt > now {
            lines.append("可再次刷新 · " + shortRetryText(retryAt, now: now))
        } else if let partialRetryAt, partialRetryAt > now {
            lines.append("部分来源可重试 · " + shortRetryText(partialRetryAt, now: now))
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    static func retryDate(from header: String?, now: Date = Date()) -> Date? {
        guard let header else { return nil }
        let trimmed = header.trimmingCharacters(in: .whitespacesAndNewlines)
        if let seconds = TimeInterval(trimmed), seconds.isFinite, seconds >= 0 {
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
