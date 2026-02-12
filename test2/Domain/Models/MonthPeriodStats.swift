//
//  MonthPeriodStats.swift
//  test2
//

import Foundation

/// Статистика за период от 1-го числа месяца до periodEndDate (только завершённые недели для текущего месяца).
struct MonthPeriodStats {
    let periodStartDate: Date
    let periodEndDate: Date
    let planned: Int   // Сколько занятий было запланировано (дни × привычки по расписанию, только привычки)
    let done: Int      // Сколько выполнено
    /// По каждой привычке (без задач): сколько из скольки.
    let perHabit: [HabitStat]
    
    struct HabitStat: Identifiable {
        let habitId: UUID
        let habitName: String
        let planned: Int
        let done: Int
        var id: UUID { habitId }
        var percentage: Int {
            guard planned > 0 else { return 0 }
            return min(100, Int(round(Double(done) / Double(planned) * 100)))
        }
        var doneText: String { "\(done) из \(planned)" }
    }
    
    var percentage: Int {
        guard planned > 0 else { return 0 }
        return min(100, Int(round(Double(done) / Double(planned) * 100)))
    }
    
    var doneText: String { "\(done) из \(planned)" }
}
