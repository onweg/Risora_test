import Foundation

struct PlanWeek: Codable, Equatable, Identifiable {
    var id: Date { start }
    var start: Date
    var focus: String
    var actionIDs: [UUID]
    var voiceActionID: UUID?
}

enum PlanError: LocalizedError {
    case closedDay, invalidSchedule, conflict
    var errorDescription: String? {
        switch self {
        case .closedDay: return "Отметки плана можно менять только за сегодня по Москве."
        case .invalidSchedule: return "Проверь дни и число занятий. Прошедшие дни уже закрыты."
        case .conflict: return "План изменился. Текущие записи сохранены."
        }
    }
}

struct PlanScores {
    let discipline: Double?
    let completion: Double?
}

extension WeeklyTarget {
    func due(on date: Date) -> Int {
        let index = (CycleCalendar.calendar.component(.weekday, from: date) + 5) % 7
        return daily?[index] ?? 0
    }

    var daysLabel: String {
        guard let daily else { return "Любые дни" }
        if daily.allSatisfy({ $0 == 2 }) { return "Ежедневно × 2" }
        if daily.allSatisfy({ $0 == 1 }) { return "Ежедневно" }
        return daily.enumerated().compactMap { index, count -> String? in
            guard count > 0 else { return nil }
            let day = ["Пн","Вт","Ср","Чт","Пт","Сб","Вс"][index]
            return count == 1 ? day : "\(day) × \(count)"
        }.joined(separator: " · ")
    }
}

extension CycleState {
    func plan(on day: Date) -> PlanWeek? {
        let week = CycleCalendar.week(day)
        return planWeeks?.first { $0.start == week }
    }

    func canLog(_ id: UUID, on date: Date, now: Date = Date()) -> Bool {
        let day = CycleCalendar.day(date), today = CycleCalendar.day(now)
        guard day <= today, let action = actions.first(where: { $0.id == id && $0.removedOn == nil }) else { return false }
        let planned = planWeeks?.contains { $0.actionIDs.contains(id) } == true
        if planned || action.rule(on: day)?.daily != nil {
            return day == today && action.target(on: day) > 0
        }
        return true
    }

    func scores(for week: PlanWeek, now: Date = Date()) -> PlanScores {
        let today = CycleCalendar.day(now)
        guard today >= week.start else { return PlanScores(discipline: nil, completion: nil) }
        var punctual = [Double](), completed = [Double]()
        let dates = (0..<7).map { CycleCalendar.adding($0, to: week.start) }
        let logs = Dictionary(grouping: days.filter { $0.day >= week.start && $0.day <= min(dates[6], today) }, by: \.actionID)
        for id in week.actionIDs {
            guard let rule = actions.first(where: { $0.id == id })?.rule(on: week.start) else { continue }
            let actual = logs[id] ?? []
            let total = actual.reduce(0) { $0 + $1.count }
            completed.append(Double(min(total, rule.count)) / Double(rule.count))
            guard let daily = rule.daily else { continue }
            var due = 0, onTime = 0
            for (day, target) in zip(dates, daily) where day <= today && target > 0 {
                let credited = min(target, actual.first { $0.day == day }?.count ?? 0)
                // Today's unfilled slots stay open until midnight.
                due += day < today ? target : credited
                onTime += credited
            }
            if due > 0 { punctual.append(Double(onTime) / Double(due)) }
        }
        func mean(_ values: [Double]) -> Double? {
            values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        }
        return PlanScores(discipline: mean(punctual), completion: mean(completed))
    }

    mutating func saveRule(_ rule: WeeklyTarget, for id: UUID, following: Bool, now: Date = Date()) throws {
        guard let i = actions.firstIndex(where: { $0.id == id && $0.removedOn == nil }),
              let week = plan(on: rule.from), week.start == rule.from, week.actionIDs.contains(id) else {
            throw PlanError.invalidSchedule
        }
        let today = CycleCalendar.day(now)
        guard CycleCalendar.adding(7, to: week.start) > today else { throw PlanError.closedDay }
        let previous = actions[i].rule(on: rule.from)
        for offset in 0..<7 where CycleCalendar.adding(offset, to: week.start) < today {
            guard (previous?.daily?[offset] ?? 0) == (rule.daily?[offset] ?? 0) else { throw PlanError.closedDay }
        }
        for item in planWeeks ?? [] where item.actionIDs.contains(id) &&
            (item.start == week.start || (following && item.start > week.start)) {
            var next = rule
            next.from = item.start
            actions[i].targets.removeAll { $0.from == item.start }
            actions[i].targets.append(next)
        }
    }

    func validatePlan() throws {
        for action in actions {
            for target in action.targets {
                if let slots = target.daily {
                    guard slots.count == 7, slots.allSatisfy({ (0...1000).contains($0) }),
                          slots.reduce(0, +) == target.count else { throw PlanError.invalidSchedule }
                }
            }
        }
        guard let weeks = planWeeks else { return }
        guard Set(weeks.map(\.start)).count == weeks.count else { throw PlanError.invalidSchedule }
        for week in weeks {
            guard cycles.contains(where: { $0.contains(week.start) }),
                  week.start == CycleCalendar.week(week.start),
                  Set(week.actionIDs).count == week.actionIDs.count,
                  week.voiceActionID.map({ week.actionIDs.contains($0) }) ?? true,
                  week.actionIDs.allSatisfy({ id in actions.contains {
                      $0.id == id && $0.targets.contains { $0.from == week.start }
                  } }) else { throw PlanError.invalidSchedule }
        }
    }
}
