import Foundation
import Security

// The extension can read the selected ID, but not the app's diary.
struct SafariTracking: Codable, Equatable {
    let sourceID: UUID?

    init(log: UsageLog?) {
        let source = log?.sources.first { $0.website && !$0.archived && UsageLog.siteKey($0.name) == "youtube.com" }
        sourceID = source?.id
    }
}

struct SafariTotals: Codable {
    let sourceID: UUID
    var through: Date?
    var seconds: [Int: Int] = [:]

    // Clamp overlaps, repeat deliveries and delayed browser callbacks. No history of pages.
    mutating func record(from start: Date, to end: Date, tracking: SafariTracking, now: Date = Date()) -> Bool {
        guard tracking.sourceID == sourceID,
              start < end, end.timeIntervalSince(start) <= 20, end <= now.addingTimeInterval(2),
              now.timeIntervalSince(end) <= 120 else { return false }
        let begin = max(start, through ?? start)
        let limit = Int(end.timeIntervalSince1970.rounded(.down))
        var cursor = Int(begin.timeIntervalSince1970.rounded(.down))
        guard cursor < limit else { return false }
        while cursor < limit {
            let day = CycleCalendar.day(Date(timeIntervalSince1970: Double(cursor)))
            let until = min(limit, Int(CycleCalendar.adding(1, to: day).timeIntervalSince1970))
            seconds[Int(day.timeIntervalSince1970), default: 0] += until - cursor
            cursor = until
        }
        // Only a short transfer buffer is needed. Permanent reports are in CycleStore.
        seconds = seconds.filter { $0.key >= limit - 120 * 86400 }
        through = end
        return true
    }
}

extension UsageLog {
    mutating func importSafari(_ totals: SafariTotals) {
        guard let i = sources.firstIndex(where: { $0.id == totals.sourceID && $0.website && !$0.archived }),
              let end = totals.through, end > (sources[i].lastSafariEnd ?? .distantPast) else { return }
        let earlier = sources[i].safariImported ?? [:]
        for (key, total) in totals.seconds where (1...86400).contains(total) {
            let delta = total - (earlier[key] ?? 0)
            guard delta > 0 else { continue }
            let date = Date(timeIntervalSince1970: Double(key))
            guard CycleCalendar.day(date) == date else { continue }
            if let index = days.firstIndex(where: { $0.sourceID == totals.sourceID && $0.day == date }) {
                days[index].measured = min(86400, days[index].measured + delta)
            } else {
                days.append(UsageDay(sourceID: totals.sourceID, day: date, measured: delta))
            }
        }
        // Keep this cursor even if the user later deletes a day's measurements.
        sources[i].lastSafariEnd = end
        sources[i].safariImported = totals.seconds
    }
}

enum SafariExchange {
    private static let group = "SMPKNPT46X.com.onweg.risora.SafariTime"
    private static let service = "com.onweg.risora.local-safari-time.v1"
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrAccessGroup as String: group,
         kSecAttrService as String: service, kSecAttrAccount as String: key]
    }

    private static func read<T: Decodable>(_ key: String, as type: T.Type) throws -> T? {
        var request = query(key)
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let bytes = item as? Data else { throw CycleError.unavailable }
        return try JSONDecoder().decode(type, from: bytes)
    }

    private static func write<T: Encodable>(_ value: T, key: String) throws {
        let request = query(key)
        let data = try JSONEncoder().encode(value)
        let update = [kSecValueData as String: data]
        var status = SecItemUpdate(request as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var attributes = request
            attributes[kSecValueData as String] = data
            attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(attributes as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw CycleError.unavailable }
    }

    static func configure(_ tracking: SafariTracking) throws {
        let old = try read("selected", as: SafariTracking.self)
        guard old != tracking else { return }
        try write(tracking, key: "selected")
        if old?.sourceID != tracking.sourceID {
            SecItemDelete(query("totals") as CFDictionary)
        }
    }

    static func totals() throws -> SafariTotals? { try read("totals", as: SafariTotals.self) }

    private static let lock = NSLock()
    static func record(from start: Date, to end: Date) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let tracking = try read("selected", as: SafariTracking.self),
              let id = tracking.sourceID else { return false }
        var snapshot = try totals() ?? SafariTotals(sourceID: id)
        if snapshot.sourceID != id { snapshot = SafariTotals(sourceID: id) }
        guard snapshot.record(from: start, to: end, tracking: tracking) else { return false }
        try write(snapshot, key: "totals")
        return true
    }
}
