//
//  GetMonthPeriodStatsUseCase.swift
//  test2
//

import Foundation

protocol GetMonthPeriodStatsUseCaseProtocol {
    /// Статистика за период от 1-го числа месяца до periodEndDay (7, 14, 21, 28 или последний день месяца).
    /// Для текущего месяца можно передать nil — тогда periodEndDay считается до текущей границы недели (7/14/21/28) или до сегодня.
    func execute(year: Int, month: Int, periodEndDay: Int?) -> MonthPeriodStats?
}

class GetMonthPeriodStatsUseCase: GetMonthPeriodStatsUseCaseProtocol {
    private let habitRepository: HabitRepositoryProtocol
    private let calendar = Calendar.current
    
    init(habitRepository: HabitRepositoryProtocol) {
        self.habitRepository = habitRepository
    }
    
    func execute(year: Int, month: Int, periodEndDay: Int?) -> MonthPeriodStats? {
        guard let monthStart = calendar.date(from: DateComponents(year: year, month: month, day: 1)) else {
            return nil
        }
        let range = calendar.range(of: .day, in: .month, for: monthStart)!
        let lastDayOfMonth = range.count
        let effectiveEndDay: Int
        if let end = periodEndDay {
            effectiveEndDay = min(end, lastDayOfMonth)
        } else {
            let today = calendar.component(.day, from: Date())
            let currentYear = calendar.component(.year, from: Date())
            let currentMonth = calendar.component(.month, from: Date())
            if year == currentYear && month == currentMonth {
                // Текущий месяц: 1–7, 1–14, 1–21, 1–28, затем с 1 по конец месяца
                if today < 7 {
                    effectiveEndDay = 0
                } else if today < 14 {
                    effectiveEndDay = 7
                } else if today < 21 {
                    effectiveEndDay = 14
                } else if today < 28 {
                    effectiveEndDay = 21
                } else {
                    effectiveEndDay = lastDayOfMonth
                }
            } else {
                effectiveEndDay = lastDayOfMonth
            }
        }
        // Если effectiveEndDay == 0 (первые 6 дней месяца), период пустой
        guard effectiveEndDay >= 1,
              let periodEndDate = calendar.date(byAdding: .day, value: effectiveEndDay - 1, to: monthStart) else {
            let periodStart = calendar.startOfDay(for: monthStart)
            return MonthPeriodStats(
                periodStartDate: periodStart,
                periodEndDate: periodStart,
                planned: 0,
                done: 0,
                perHabit: []
            )
        }
        let periodStart = calendar.startOfDay(for: monthStart)
        let periodEnd = calendar.startOfDay(for: periodEndDate)
        
        var planned = 0
        var current = periodStart
        var habitPlanned: [UUID: Int] = [:]
        var habitNames: [UUID: String] = [:]
        while current <= periodEnd {
            let habits = habitRepository.getAllHabitsIncludingDeleted(forDate: current)
            let weekday = calendar.component(.weekday, from: current)
            for habit in habits where !habit.isTask && habit.activeWeekdays.contains(weekday) {
                planned += 1
                habitPlanned[habit.id, default: 0] += 1
                habitNames[habit.id] = habit.name
            }
            current = calendar.date(byAdding: .day, value: 1, to: current) ?? current
        }
        
        let done = habitRepository.getTotalCompletionsCount(from: periodStart, to: periodEnd)
        
        var perHabit: [MonthPeriodStats.HabitStat] = []
        for (habitId, p) in habitPlanned {
            let name = habitNames[habitId] ?? ""
            let d = habitRepository.getCompletionsCountForPeriod(habitId: habitId, from: periodStart, to: periodEnd)
            perHabit.append(MonthPeriodStats.HabitStat(habitId: habitId, habitName: name, planned: p, done: d))
        }
        perHabit.sort { $0.habitName.localizedCaseInsensitiveCompare($1.habitName) == .orderedAscending }
        
        return MonthPeriodStats(
            periodStartDate: periodStart,
            periodEndDate: periodEnd,
            planned: planned,
            done: done,
            perHabit: perHabit
        )
    }
}
