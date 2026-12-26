import Foundation

struct TodayItem: Identifiable {
    let action: CycleAction
    let count: Int
    let due: Int
    let flexible: Bool
    let weeklyTotal: Int
    let weeklyGoal: Int
    var id: UUID { action.id }
    var done: Bool { count >= max(1, due) }
    var nextCount: Int { done ? count - 1 : count + 1 }
}

typealias TodayPage = ChecklistPage<TodayItem>

struct ChecklistPage<Item> {
    let index: Int
    let total: Int
    let items: [Item]

    init(items: [Item], size: Int, requested: Int) {
        let size = max(1, size)
        total = max(1, (items.count + size - 1) / size)
        index = min(max(0, requested), total - 1)
        self.items = Array(items.dropFirst(index * size).prefix(size))
    }

    // Widget navigation is transient. Keep it out of the user's history and backups.
    static func read(from defaults: UserDefaults, day: Date, size: Int) -> Int {
        let page = defaults.dictionary(forKey: "today.page.\(size)")
        guard page?["day"] as? Date == CycleCalendar.day(day) else { return 0 }
        return page?["index"] as? Int ?? 0
    }

    static func save(_ index: Int, to defaults: UserDefaults, day: Date, size: Int) {
        defaults.set(["day": CycleCalendar.day(day), "index": index], forKey: "today.page.\(size)")
    }
}

extension CycleState {
    func todayChecklist(on date: Date) -> [TodayItem] {
        let day = CycleCalendar.day(date)
        let week = CycleCalendar.week(day)
        var scheduled = [TodayItem]()
        var flexible = [TodayItem]()
        var extra = [TodayItem]()
        // Keep the order stable while checking off items, even at a page boundary.
        for action in pinned + actions.filter({ !$0.archived && !pinnedIDs.contains($0.id) }) {
            guard !action.legacyNegative, let rule = action.rule(on: day), canLog(action.id, on: day, now: date) else { continue }
            let done = count(action.id, on: day) ?? 0
            let before = count(action.id, from: week, to: day)
            let item = TodayItem(action: action, count: done, due: rule.due(on: day),
                                 flexible: rule.daily == nil, weeklyTotal: before + done, weeklyGoal: rule.count)
            if item.due > 0 {
                scheduled.append(item)
            } else if item.flexible {
                if before < rule.count || done > 0 || pinnedIDs.contains(action.id) { flexible.append(item) }
            } else if pinnedIDs.contains(action.id) || done > 0 {
                extra.append(item)
            }
        }
        return scheduled + flexible + extra
    }

    // Re-check the displayed value inside the coordinated transaction. A delayed or
    // repeated tap should never undo a newer edit or create a mark for yesterday.
    mutating func markFromWidget(id: UUID, day: Date, expected: Int, desired: Int, now: Date = Date()) throws {
        guard legacyImported, CycleCalendar.day(day) == CycleCalendar.day(now),
              let row = todayChecklist(on: now).first(where: { $0.id == id }),
              row.count == expected, desired == row.nextCount || (expected > 0 && desired == expected - 1)
        else { return }
        try setCount(desired == 0 ? nil : desired, for: id, on: now, now: now)
    }
}
