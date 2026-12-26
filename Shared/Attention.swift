import Foundation

struct UsageSource: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var website = false
    var archived = false
    var started: Date?
    var missedStop = false
    var lastSafariEnd: Date?
    var safariImported: [Int: Int]?
}

struct UsageDay: Codable, Equatable {
    var sourceID: UUID
    let day: Date
    var measured = 0
    var overrideSeconds: Int?
    var seconds: Int { overrideSeconds ?? measured }
}

struct UsageRank: Identifiable {
    let source: UsageSource
    let seconds: Int
    let days: Int
    var id: UUID { source.id }
    static func label(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) с" }
        let minutes = seconds / 60
        return minutes >= 60 ? "\(minutes / 60) ч \(minutes % 60) мин" : "\(minutes) мин"
    }
}

struct UsageLog: Codable, Equatable {
    var sources = [UsageSource(name: "YouTube"), UsageSource(name: "VK")]
    var days = [UsageDay]()

    // Keep only sources with recorded days for historical reports.
    private var pastSources: [UsageSource]?
    // Keep the old keys so an upgrade never restores a site the user removed.
    private var siteTimerConfigured: Bool?
    private var timerSiteID: UUID?
    var needsWebsiteSetup: Bool {
        siteTimerConfigured != true || timerSiteID != nil ||
            sources.contains { $0.website && ($0.started != nil || $0.missedStop) }
    }

    static let youtubeHosts = ["youtube.com", "www.youtube.com", "m.youtube.com"]
    static func siteKey(_ name: String) -> String {
        let lower = name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let host = URLComponents(string: lower.contains("://") ? lower : "https://" + lower)?.host ?? lower
        return youtubeHosts.contains(host) ? "youtube.com" : host
    }

    mutating func prepareWebsites() {
        if siteTimerConfigured != true && timerSiteID == nil &&
            !sources.contains(where: { $0.website && Self.siteKey($0.name) == "youtube.com" }) {
            sources.append(UsageSource(name: "youtube.com", website: true))
        }
        siteTimerConfigured = true
        timerSiteID = nil
        // Discard unfinished manual sessions without adding unobserved time.
        for i in sources.indices where sources[i].website {
            sources[i].started = nil
            sources[i].missedStop = false
        }
    }

    mutating func removeSource(_ id: UUID, now: Date = Date()) {
        guard let i = sources.firstIndex(where: { $0.id == id }) else { return }
        if !sources[i].website && sources[i].started != nil { finish(i, now: now) }
        var removed = sources.remove(at: i)
        if days.contains(where: { $0.sourceID == id }) {
            removed.started = nil
            removed.missedStop = false
            pastSources = (pastSources ?? []) + [removed]
        }
    }

    mutating func addSource(name: String, website: Bool) -> UUID {
        let new = UsageSource(name: name, website: website)
        if let index = pastSources?.firstIndex(where: {
            $0.website == website && (website ? Self.siteKey($0.name) == Self.siteKey(name) :
                $0.name.caseInsensitiveCompare(name) == .orderedSame)
        }), let previous = pastSources?.remove(at: index) {
            // Keep the daily totals together without reactivating old shortcuts.
            for i in days.indices where days[i].sourceID == previous.id {
                days[i].sourceID = new.id
            }
        }
        sources.append(new)
        return new.id
    }

    private var reportSources: [UsageSource] { sources + (pastSources ?? []) }

    func validate() throws {
        let ids = Set(reportSources.map(\.id))
        guard ids.count == reportSources.count,
              reportSources.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              Set(days.map { "\($0.sourceID):\($0.day.timeIntervalSince1970)" }).count == days.count,
              days.allSatisfy({ ids.contains($0.sourceID) && $0.day == CycleCalendar.day($0.day) &&
                  (0...86400).contains($0.measured) && (0...86400).contains($0.seconds) })
        else { throw CycleError.invalidData }
    }

    func ranking(from start: Date, to end: Date) -> [UsageRank] {
        let records = Dictionary(grouping: days.filter { $0.day >= start && $0.day < end }, by: \.sourceID)
        return reportSources.compactMap { source -> UsageRank? in
            guard let rows = records[source.id] else { return nil }
            return UsageRank(source: source, seconds: rows.reduce(0) { $0 + $1.seconds }, days: rows.count)
        }.sorted { $0.seconds == $1.seconds ? $0.source.name < $1.source.name : $0.seconds > $1.seconds }
    }

    func record(_ id: UUID, on date: Date) -> UsageDay? {
        days.first { $0.sourceID == id && $0.day == CycleCalendar.day(date) }
    }

    mutating func setTotal(_ seconds: Int?, for id: UUID, on date: Date, now: Date = Date()) throws {
        let day = CycleCalendar.day(date)
        guard day <= CycleCalendar.day(now), sources.contains(where: { $0.id == id }),
              (0...86400).contains(seconds ?? 0) else { throw CycleError.invalidData }
        var entry = record(id, on: day) ?? UsageDay(sourceID: id, day: day)
        entry.overrideSeconds = seconds
        days.removeAll { $0.sourceID == id && $0.day == day }
        if seconds != nil || entry.measured > 0 { days.append(entry) }
    }

    // Only closed sessions count. A missing close trigger must not count an entire night.
    mutating func event(_ id: UUID, opening: Bool, now: Date = Date()) {
        guard let i = sources.firstIndex(where: { $0.id == id && !$0.archived && !$0.website }) else { return }
        if opening {
            if let start = sources[i].started {
                if now.timeIntervalSince(start) < 3 { return }
                sources[i].missedStop = true
            }
            sources[i].started = now
            return
        }
        finish(i, now: now)
    }

    private mutating func finish(_ i: Int, now: Date) {
        let id = sources[i].id
        guard let start = sources[i].started, now >= start else { return }
        sources[i].started = nil
        guard now.timeIntervalSince(start) <= 12 * 3600 else { sources[i].missedStop = true; return }
        addTime(id, from: start, to: now)
    }

    private mutating func addTime(_ id: UUID, from start: Date, to now: Date) {
        var cursor = start
        while cursor < now {
            let day = CycleCalendar.day(cursor)
            let until = min(now, CycleCalendar.adding(1, to: day))
            let seconds = Int(until.timeIntervalSince(cursor).rounded())
            if seconds > 0 {
                if let index = days.firstIndex(where: { $0.sourceID == id && $0.day == day }) {
                    days[index].measured = min(86400, days[index].measured + seconds)
                } else {
                    days.append(UsageDay(sourceID: id, day: day, measured: seconds))
                }
            }
            cursor = until
        }
    }
}

struct HabitCounter: Identifiable {
    let habit: CycleAction
    let alias: String
    let count: Int
    var id: UUID { habit.id }
}

extension CycleState {
    mutating func prepareAttention() {
        guard usage == nil else { return }
        usage = UsageLog()
        for i in actions.indices where actions[i].legacyNegative && actions[i].removedOn == nil {
            actions[i].archived = false
            pinnedIDs.removeAll { $0 == actions[i].id }
        }
    }

    func counters(on date: Date) -> [HabitCounter] {
        actions.filter(\.legacyNegative).enumerated().compactMap { index, habit in
            guard habit.removedOn == nil else { return nil }
            return HabitCounter(habit: habit, alias: habit.widgetAlias ?? "Привычка \(index + 1)",
                         count: count(habit.id, on: date) ?? 0)
        }
    }

    mutating func changeIncident(id: UUID, day: Date, expected: Int, delta: Int, now: Date = Date()) throws {
        guard legacyImported, CycleCalendar.day(day) == CycleCalendar.day(now),
              actions.contains(where: { $0.id == id && $0.legacyNegative && !$0.archived }),
              (count(id, on: now) ?? 0) == expected, delta == -1 || delta == 1,
              (0...100000).contains(expected + delta) else { return }
        try setCount(expected + delta == 0 ? nil : expected + delta, for: id, on: now, now: now)
    }
}
