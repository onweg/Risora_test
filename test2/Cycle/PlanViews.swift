import SwiftUI

struct WeekScoreView: View {
    let state: CycleState
    let week: PlanWeek

    var body: some View {
        let scores = state.scores(for: week)
        HStack(spacing: 16) {
            metric("Дисциплина", scores.discipline, .indigo)
            metric("Выполнение плана", scores.completion, .teal)
        }
    }

    private func metric(_ label: String, _ value: Double?, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "—")
                .font(.title2.bold()).monospacedDigit()
            ProgressView(value: value ?? 0).tint(color)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PlanOverview: View {
    @ObservedObject var model: CycleViewModel
    let week: PlanWeek
    @State private var editFocus = false
    @State private var text = ""
    var body: some View {
        Section("Цель недели") {
            if !week.focus.isEmpty { Text(week.focus) }
            if CycleCalendar.adding(7, to: week.start) > Date() {
                Button(week.focus.isEmpty ? "Добавить цель" : "Изменить цель") { text = week.focus; editFocus = true }
            }
            WeekScoreView(state: model.state, week: week)
            DisclosureGroup("Как считаются проценты") {
                Text("Дисциплина учитывает только занятия с заданными днями. Пропуски фиксируются в полночь по Москве. Сегодня учитывается только сделанное.")
                Text("Выполнение плана учитывает весь объём за неделю. Каждый пункт весит одинаково и даёт до 100%. Дополнительное занятие не исправляет прошлый пропуск.")
            }.font(.caption)
        }
        .sheet(isPresented: $editFocus) {
            NavigationStack {
                Form {
                    TextField("Цель недели", text: $text, axis: .vertical)
                    if !week.focus.isEmpty {
                        Button("Удалить цель", role: .destructive) { text = "" }
                        if text.isEmpty { Text("Нажми «Сохранить», чтобы убрать цель. Действия останутся в плане.").font(.caption) }
                    }
                }
                    .navigationTitle("Цель недели")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Отмена") { editFocus = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Сохранить") {
                                if model.change({ state in
                                    guard let i = state.planWeeks?.firstIndex(where: { $0.start == week.start }),
                                          CycleCalendar.adding(7, to: week.start) > Date() else { throw PlanError.closedDay }
                                    state.planWeeks?[i].focus = text.trimmingCharacters(in: .whitespacesAndNewlines)
                                }) { editFocus = false }
                            }.disabled(week.focus.isEmpty && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
            }
        }
        Section("Действия на неделю") {
            let visible = week.actionIDs.filter { id in
                guard let removed = model.state.actions.first(where: { $0.id == id })?.removedOn else { return true }
                return week.start < CycleCalendar.week(removed)
            }
            if visible.isEmpty { Text("На эту неделю действий нет.").foregroundStyle(.secondary) }
            ForEach(visible, id: \.self) { id in
                if let action = model.state.actions.first(where: { $0.id == id }),
                   let rule = action.rule(on: week.start) {
                    NavigationLink {
                        RuleEditor(model: model, action: action, rule: rule)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            let total = model.state.count(id, from: week.start, to: CycleCalendar.adding(7, to: week.start))
                            HStack {
                                Text(action.name)
                                Spacer()
                                Text("\(total) / \(rule.count)").monospacedDigit()
                            }
                            if let detail = rule.detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
                            if let daily = rule.daily {
                                HStack(spacing: 4) {
                                    ForEach(0..<7, id: \.self) { index in
                                        slot(action, index, due: daily[index])
                                    }
                                }
                            } else { Text("В любой день").font(.caption).foregroundStyle(.secondary) }
                        }.padding(.vertical, 4)
                    }
                }
            }
        }
    }

    private func slot(_ action: CycleAction, _ index: Int, due: Int) -> some View {
        let date = CycleCalendar.adding(index, to: week.start)
        let done = model.state.count(action.id, on: date) ?? 0
        let closed = date < CycleCalendar.day(Date())
        let color: Color = due == 0 ? .secondary : done >= due ? .green : closed ? .red : .teal
        let label = due == 0 ? (done > 0 ? "+\(done)" : "·") : done >= due ? "✓" : closed && done == 0 ? "−" : "\(done)/\(due)"
        return VStack(spacing: 3) {
            Text(["Пн","Вт","Ср","Чт","Пт","Сб","Вс"][index])
            Text(label).bold()
        }.font(.caption2).foregroundStyle(color).frame(maxWidth: .infinity)
            .padding(.vertical, 4).background(color.opacity(due > 0 ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 6))
    }
}

struct RuleEditor: View {
    @ObservedObject var model: CycleViewModel
    let action: CycleAction
    let rule: WeeklyTarget
    @State private var fixed: Bool
    @State private var daily: [Int]
    @State private var count: Int
    @State private var detail: String
    @State private var following = false
    @Environment(\.dismiss) private var dismiss

    init(model: CycleViewModel, action: CycleAction, rule: WeeklyTarget) {
        self.model = model
        self.action = action
        self.rule = rule
        _fixed = State(initialValue: rule.daily != nil)
        _daily = State(initialValue: rule.daily ?? Array(repeating: 0, count: 7))
        _count = State(initialValue: rule.count)
        _detail = State(initialValue: rule.detail ?? "")
    }

    var body: some View {
        let today = CycleCalendar.day(Date())
        let target = fixed ? daily.reduce(0, +) : count
        Form {
            Section("С \(CycleCalendar.label(rule.from))") {
                Toggle("По дням недели", isOn: $fixed)
                    .disabled((0..<7).contains { i in
                        CycleCalendar.adding(i, to: rule.from) < today && (rule.daily?[i] ?? 0) > 0
                    })
                if fixed {
                    ForEach(0..<7, id: \.self) { i in
                        let date = CycleCalendar.adding(i, to: rule.from)
                        Stepper(value: $daily[i], in: 0...1000) {
                            LabeledContent(CycleCalendar.label(date, format: "EEEE, d MMM"), value: "\(daily[i])")
                        }.disabled(date < today)
                    }
                    LabeledContent("Всего за неделю", value: "\(target)")
                } else { Stepper("За неделю · \(count)", value: $count, in: 1...1000) }
            }
            Section("Что сделать") { TextField("Описание", text: $detail, axis: .vertical) }
            Toggle("Применить и к следующим неделям плана", isOn: $following)
            if let error = model.error { Text(error).foregroundStyle(.red) }
            Button("Сохранить") {
                let updated = WeeklyTarget(from: rule.from, count: target, daily: fixed ? daily : nil, detail: detail)
                if model.change({ try $0.saveRule(updated, for: action.id, following: following) }) { dismiss() }
            }.disabled(target == 0)
        }
        .disabled(CycleCalendar.adding(7, to: rule.from) <= today)
        .navigationTitle(action.name)
    }
}

struct PlanBrowser: View {
    @ObservedObject var model: CycleViewModel
    @State var start: Date
    var body: some View {
        List {
            Picker("Неделя", selection: $start) {
                ForEach(model.state.planWeeks ?? []) { week in
                    Text("\(CycleCalendar.label(week.start)) – \(CycleCalendar.label(CycleCalendar.adding(6, to: week.start)))").tag(week.start)
                }
            }
            if let week = model.state.plan(on: start) {
                PlanOverview(model: model, week: week)
                NavigationLink("Открыть календарь") { CalendarPlanView(model: model, week: start) }
            }
        }.navigationTitle("Мой план")
    }
}
