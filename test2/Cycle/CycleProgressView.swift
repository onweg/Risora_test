import SwiftUI
import CoreData
import AVFoundation
import UniformTypeIdentifiers

struct CycleProgressView: View {
    @ObservedObject var model: CycleViewModel
    let openReview: (Date) -> Void
    @State private var cycleID: UUID?
    @State private var week = 1
    @State private var editingReview: ReviewRoute?
    private var cycle: TwelveWeekCycle { model.state.cycles.first { $0.id == cycleID } ?? model.state.currentCycle }
    private var start: Date { CycleCalendar.adding((week - 1) * 7, to: cycle.start) }
    var body: some View {
        List {
            Section {
                if model.state.cycles.count > 1 {
                    Picker("Цикл", selection: Binding(get: { cycle.id }, set: { cycleID = $0; week = 1 })) {
                        ForEach(model.state.cycles) { item in
                            Text(CycleCalendar.label(item.start, format: "d MMM yyyy")).tag(item.id)
                        }
                    }
                }
                Text(cycle.title(on: Date())).font(.title2.bold())
                ProgressView(value: cycle.elapsed(on: Date()))
                Text("\(CycleCalendar.label(cycle.start)) — \(CycleCalendar.label(cycle.lastDay, format: "d MMM yyyy"))")
                    .foregroundStyle(.secondary)
                Picker("Посмотреть неделю", selection: $week) {
                    ForEach(1...12, id: \.self) { Text("Неделя \($0)").tag($0) }
                }
                Text("\(CycleCalendar.label(start)) — \(CycleCalendar.label(CycleCalendar.adding(6, to: start)))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                NavigationLink {
                    ReflectionReportView(model: model, start: start, end: CycleCalendar.adding(7, to: start), cycle: false)
                } label: { Label("Подвести итоги недели", systemImage: "text.book.closed") }
                    .disabled(start > Date()).accessibilityIdentifier("weekReport")
                NavigationLink {
                    ReflectionReportView(model: model, start: cycle.start, end: cycle.end, cycle: true)
                } label: { Label("Подвести итоги 12 недель", systemImage: "chart.bar.doc.horizontal") }
                    .accessibilityIdentifier("cycleReport")
                NavigationLink("План недели и календарь") { CalendarPlanView(model: model, week: start) }
            }
            if let planned = model.state.plan(on: start) {
                PlanOverview(model: model, week: planned)
            } else {
            Section("Сделано за неделю") {
                ForEach(model.state.actions.filter { action in
                    !action.legacyNegative && ((!action.archived && action.createdAt < CycleCalendar.adding(7, to: start)) ||
                        model.state.count(action.id, from: start, to: CycleCalendar.adding(7, to: start)) > 0)
                }) { action in
                    let count = model.state.count(action.id, from: start, to: CycleCalendar.adding(7, to: start))
                    let target = action.target(on: start)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack { Text(action.name); Spacer(); Text("\(count) / \(target)").monospacedDigit() }
                        if target > 0 { ProgressView(value: Double(min(count, target)), total: Double(target)) }
                    }
                }
                Text("Без отметки нельзя узнать, было ли действие выполнено. Здесь считаются только твои записи.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            }
            Section("Деньги за неделю") {
                let entries = model.state.money.filter { $0.date >= start && $0.date < CycleCalendar.adding(7, to: start) }
                LabeledContent("Доход", value: MoneyAmount.label(entries.filter { $0.kopecks > 0 }.reduce(0) { $0 + $1.kopecks }))
                LabeledContent("Расход", value: MoneyAmount.label(-entries.filter { $0.kopecks < 0 }.reduce(0) { $0 + $1.kopecks }))
            }
            Section("Итоги недели") {
                Button { openReview(start) } label: { Label("Рассказать или написать", systemImage: "mic") }
                    .disabled(start > Date())
                ForEach(model.state.reviews.filter { $0.week == start && (!$0.text.isEmpty || $0.audioFile != nil) }.sorted { $0.createdAt > $1.createdAt }) { review in
                    Button { editingReview = ReviewRoute(id: review.id) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(review.session == nil ? (review.isDraft ? "Черновик" : CycleCalendar.label(review.createdAt, format: "d MMM, HH:mm")) : review.caption,
                                  systemImage: review.audioFile == nil ? "text.alignleft" : "waveform")
                            if !review.text.isEmpty { Text(review.text).lineLimit(2).foregroundStyle(.secondary) }
                        }
                    }
                }
            }
            Section {
                NavigationLink("Все голосовые и текстовые записи") { ReviewHistoryView(model: model) }
                NavigationLink("Сравнить циклы") { CycleComparisonView(model: model) }
            }
        }
        .navigationTitle("Мои 12 недель")
        .onAppear { if cycleID == nil { cycleID = cycle.id; week = cycle.weekNumber(on: Date()) } }
        .sheet(item: $editingReview) { ReviewEditor(model: model, id: $0.id) }
    }
}

