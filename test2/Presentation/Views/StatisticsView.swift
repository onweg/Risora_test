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
                    statsCard(stats: stats, periodSubtitle: viewModel.periodSubtitle(for: index), isEmpty: viewModel.isPeriodEmpty(for: index))
                    if !stats.perHabit.isEmpty {
                        Text("По каждой привычке")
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
                
                if index == viewModel.currentMonthIndex {
                    Text("Свайп вправо — предыдущие месяцы")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else if index == 0 {
                    Text("Свайп влево — к текущему месяцу")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Text("Свайп вправо — старые месяцы · влево — к текущему")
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
    
    private func statsCard(stats: MonthPeriodStats, periodSubtitle: String, isEmpty: Bool) -> some View {
        VStack(spacing: 20) {
            Text(periodSubtitle)
                .font(.subheadline)
                .foregroundColor(.secondary)

            if isEmpty {
                ZStack {
                    Circle()
                        .stroke(Color(.systemGray4), lineWidth: 14)
                        .frame(width: 140, height: 140)
                    Text("Нет данных")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                Text("Добавьте привычки с расписанием на эти дни")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            } else {
                ZStack {
                    // Фон — не выполнено (серая дуга)
                    Circle()
                        .stroke(Color(.systemGray4), lineWidth: 14)
                        .frame(width: 140, height: 140)
                    // Выполнено — цветная дуга
                    Circle()
                        .trim(from: 0, to: CGFloat(stats.percentage) / 100)
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                        .frame(width: 140, height: 140)
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 2) {
                        Text("\(stats.percentage)%")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(.primary)
                        Text(stats.doneText)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGray6))
        .cornerRadius(16)
    }
    
    private var pageIndicator: some View {
        Text("\(viewModel.currentPage + 1) из \(viewModel.months.count)")
            .font(.caption)
            .foregroundColor(.secondary)
            .padding(.vertical, 12)
    }
}
