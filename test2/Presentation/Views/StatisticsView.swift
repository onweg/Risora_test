//
//  StatisticsView.swift
//  test2
//

import SwiftUI

struct StatisticsView: View {
    @StateObject private var viewModel: MonthlyStatsViewModel
    
    init(viewModel: MonthlyStatsViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                TabView(selection: $viewModel.currentPage) {
                    ForEach(0..<viewModel.months.count, id: \.self) { index in
                        monthPage(index: index)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .onChange(of: viewModel.currentPage) { _, newValue in
                    viewModel.loadStatsIfNeeded(for: newValue)
                }
                
                pageIndicator
            }
            .navigationTitle("Статистика")
            .navigationBarTitleDisplayMode(.large)
            .onAppear {
                viewModel.loadData()
            }
        }
    }
    
    private func monthPage(index: Int) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(viewModel.monthTitle(for: index))
                    .font(.title2.bold())
                    .foregroundColor(.primary)
                
                if let stats = viewModel.statsByIndex[index] {
                    statsCard(stats: stats, periodSubtitle: viewModel.periodSubtitle(for: index))
                    if !stats.perHabit.isEmpty {
                        Text("По привычкам")
                            .font(.headline)
                            .foregroundColor(.primary)
                            .padding(.top, 8)
                        ForEach(stats.perHabit) { habit in
                            HStack {
                                Text(habit.habitName)
                                    .font(.subheadline)
                                    .foregroundColor(.primary)
                                Spacer()
                                Text(habit.doneText)
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                                Text("\(habit.percentage)%")
                                    .font(.subheadline.bold())
                                    .foregroundColor(.secondary)
                                    .frame(width: 36, alignment: .trailing)
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, 12)
                            .background(Color(.systemGray6))
                            .cornerRadius(8)
                        }
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 40)
                }
                
                if index > 0 {
                    Text("Свайп вправо — более свежий месяц")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Text("Свайп влево — более ранний месяц")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding()
        }
        .onAppear {
            viewModel.loadStatsIfNeeded(for: index)
        }
    }
    
    private func statsCard(stats: MonthPeriodStats, periodSubtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(periodSubtitle)
                .font(.subheadline)
                .foregroundColor(.secondary)
            
            if stats.planned == 0 && stats.done == 0 {
                Text("Период ещё не завершён")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Text("Ожидайте конца первой недели (7-го числа)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(stats.percentage)%")
                        .font(.system(size: 56, weight: .bold))
                        .foregroundColor(.primary)
                    Spacer()
                }
                Text(stats.doneText)
                    .font(.title3)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.systemGray6))
        .cornerRadius(12)
    }
    
    private var pageIndicator: some View {
        Text("\(viewModel.currentPage + 1) из \(viewModel.months.count)")
            .font(.caption)
            .foregroundColor(.secondary)
            .padding(.vertical, 12)
    }
}
