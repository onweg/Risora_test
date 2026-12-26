import Foundation

extension CycleState {
    // Deleting an action ends its schedule. Closed days remain part of the original report.
    mutating func removeAction(_ id: UUID, now: Date = Date()) {
        guard let index = actions.firstIndex(where: { $0.id == id && $0.removedOn == nil }) else { return }
        let today = CycleCalendar.day(now)
        let current = CycleCalendar.week(today)
        pinnedIDs.removeAll { $0 == id }
        if preferences.moneyActionID == id { preferences.moneyActionID = nil }
        calendarPlan?.links.removeAll { $0.actionID == id }

        if var weeks = planWeeks {
            for i in weeks.indices where weeks[i].start >= current && weeks[i].actionIDs.contains(id) {
                if weeks[i].voiceActionID == id { weeks[i].voiceActionID = nil }
                if weeks[i].start == current,
                   let target = actions[index].targets.firstIndex(where: { $0.from == current }),
                   var daily = actions[index].targets[target].daily {
                    for offset in daily.indices {
                        let day = CycleCalendar.adding(offset, to: current)
                        if day > today { daily[offset] = 0 }
                        if day == today { daily[offset] = min(daily[offset], count(id, on: day) ?? 0) }
                    }
                    let due = daily.reduce(0, +)
                    if due > 0 {
                        actions[index].targets[target].daily = daily
                        actions[index].targets[target].count = due
                        continue
                    }
                }
                weeks[i].actionIDs.removeAll { $0 == id }
            }
            planWeeks = weeks
        }

        let hasHistory = days.contains { $0.actionID == id } ||
            reviews.contains { $0.session?.actionID == id } ||
            planWeeks?.contains { $0.actionIDs.contains(id) } == true
        if hasHistory {
            actions[index].archived = true
            actions[index].removedOn = today
        } else {
            actions.remove(at: index)
        }
    }
}
