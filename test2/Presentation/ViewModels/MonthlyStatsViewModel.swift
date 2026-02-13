//
//  MonthlyStatsViewModel.swift
//  test2
//

import Foundation
import SwiftUI

class MonthlyStatsViewModel: ObservableObject {
    @Published var months: [(year: Int, month: Int)] = []
    @Published var statsByIndex: [Int: MonthPeriodStats] = [:]
    @Published var currentPage: Int = 0
    
    private let getMonthPeriodStatsUseCase: GetMonthPeriodStatsUseCaseProtocol
    private let calendar = Calendar.current
    private let maxPastMonths = 24
    
    nonisolated init(getMonthPeriodStatsUseCase: GetMonthPeriodStatsUseCaseProtocol) {
        self.getMonthPeriodStatsUseCase = getMonthPeriodStatsUseCase
    }
    
    private func buildMonths() {
        let now = Date()
        var result: [(year: Int, month: Int)] = []
        for i in 0..<maxPastMonths {
            guard let d = calendar.date(byAdding: .month, value: -i, to: now) else { continue }
            result.append((calendar.component(.year, from: d), calendar.component(.month, from: d)))
        }
        months = result
    }
    
    func loadData() {
        if months.isEmpty {
            buildMonths()
        }
        for index in 0..<min(3, months.count) {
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
    
    func refresh() {
        statsByIndex.removeAll()
        loadData()
    }
}
