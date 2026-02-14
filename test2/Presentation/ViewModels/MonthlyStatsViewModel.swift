//
//  MonthlyStatsViewModel.swift
//  test2
//

import Foundation
import SwiftUI

class MonthlyStatsViewModel: ObservableObject {
    @Published var months: [(year: Int, month: Int)] = []
    @Published var statsByIndex: [Int: MonthPeriodStats] = [:]
    /// Текущая страница: 0 = самый старый месяц (слева), months.count - 1 = текущий месяц (справа).
    @Published var currentPage: Int = 0

    private let getMonthPeriodStatsUseCase: GetMonthPeriodStatsUseCaseProtocol
    private let calendar = Calendar.current
    private let maxPastMonths = 24

    nonisolated init(getMonthPeriodStatsUseCase: GetMonthPeriodStatsUseCaseProtocol) {
        self.getMonthPeriodStatsUseCase = getMonthPeriodStatsUseCase
    }

    /// Месяцы: индекс 0 = самый старый (слева), последний индекс = текущий месяц (справа). Свайп вправо — к старым.
    private func buildMonths() {
        let now = Date()
        var result: [(year: Int, month: Int)] = []
        for i in 0..<maxPastMonths {
            let monthsAgo = maxPastMonths - 1 - i
            guard let d = calendar.date(byAdding: .month, value: -monthsAgo, to: now) else { continue }
            result.append((calendar.component(.year, from: d), calendar.component(.month, from: d)))
        }
        months = result
    }

    func loadData() {
        if months.isEmpty {
            buildMonths()
            currentPage = months.isEmpty ? 0 : months.count - 1
        }
        let start = max(0, currentPage - 2)
        let end = min(months.count, currentPage + 3)
        for index in start..<end {
            loadStatsIfNeeded(for: index)
        }
    }
    
    func loadStatsIfNeeded(for index: Int) {
        guard index >= 0, index < months.count, statsByIndex[index] == nil else { return }
        let (year, month) = months[index]
        statsByIndex[index] = getMonthPeriodStatsUseCase.execute(year: year, month: month, periodEndDay: nil)
    }
    
    func monthTitle(for index: Int) -> String {
        guard index >= 0, index < months.count else { return "" }
        let (year, month) = months[index]
        let date = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "LLLL yyyy"
        return formatter.string(from: date).capitalized
    }
    
    func periodSubtitle(for index: Int) -> String {
        guard let stats = statsByIndex[index] else { return "…" }
        let from = calendar.component(.day, from: stats.periodStartDate)
        let to = calendar.component(.day, from: stats.periodEndDate)
        return "с \(from) по \(to) число"
    }

    func isPeriodEmpty(for index: Int) -> Bool {
        guard let stats = statsByIndex[index] else { return true }
        return stats.planned == 0 && stats.done == 0
    }
    
    /// Индекс текущего месяца (последняя страница).
    var currentMonthIndex: Int { max(0, months.count - 1) }

    func refresh() {
        statsByIndex.removeAll()
        loadData()
    }
}
