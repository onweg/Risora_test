import SwiftUI

struct CounterListView: View {
    @ObservedObject var model: CycleViewModel
    @State private var adding = false
    @State private var pendingRemoval: CycleAction?
    var body: some View {
        let today = CycleCalendar.day(Date())
        let items = model.state.counters(on: today)
        List {
            Section {
                ForEach(items.filter { !$0.habit.archived }) { item in
                    HStack {
                        NavigationLink {
                            CounterEditor(model: model, item: item)
                        } label: {
                            VStack(alignment: .leading) {
                                Text(item.habit.name)
                                Text(item.habit.hideFromWidget == true ? "Скрыто на виджете" : "На виджете · \(item.alias)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        change(item, today, -1)
                        Text("\(item.count)").monospacedDigit()
                        change(item, today, 1)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Удалить", role: .destructive) { pendingRemoval = item.habit }
                    }
                }
                Button("Добавить привычку", systemImage: "plus") { adding = true }
            } header: { Text("Случаи сегодня") } footer: {
                Text("Нажми на название, чтобы изменить его или подпись для виджета «Самоконтроль». Отметки не меняют процент выполнения плана.")
            }
            if items.contains(where: { $0.habit.archived }) {
                Section("Не отслеживаю") {
                    ForEach(items.filter { $0.habit.archived }) { item in
                        NavigationLink(item.habit.name) { CounterEditor(model: model, item: item) }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button("Удалить", role: .destructive) { pendingRemoval = item.habit }
                            }
                    }
                }
            }
            NavigationLink("Статистика") { AttentionHistory(model: model) }
        }
        .modifier(ActionRemovalDialog(model: model, pending: $pendingRemoval))
        .navigationTitle("Вредные привычки").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $adding) { NavigationStack { CounterEditor(model: model, item: nil) } }
    }

    private func change(_ item: HabitCounter, _ day: Date, _ delta: Int) -> some View {
        Button {
            model.change { try $0.changeIncident(id: item.id, day: day, expected: item.count, delta: delta) }
        } label: {
            Image(systemName: delta > 0 ? "plus.circle" : "minus.circle").font(.title2).frame(width: 36, height: 44)
        }.buttonStyle(.borderless).disabled(delta < 0 && item.count == 0)
            .accessibilityLabel(delta > 0 ? "Добавить случай · \(item.habit.name)" : "Убрать случай · \(item.habit.name)")
    }
}

private struct CounterEditor: View {
    @ObservedObject var model: CycleViewModel
    let item: HabitCounter?
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var alias = ""
    @State private var visible = true
    @State private var tracking = true
    @State private var pendingRemoval: CycleAction?
    var body: some View {
        Form {
            Section("В приложении") {
                TextField("Название", text: $name)
                if item != nil {
                    Toggle("Отслеживать привычку", isOn: $tracking)
                    if !tracking {
                        Text("Счётчик исчезнет из виджета. Прошлые отметки сохранятся.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            Section {
                Toggle("Показывать на виджете", isOn: $visible)
                if visible { TextField("Короткая подпись", text: $alias) }
            } header: { Text("Самоконтроль") } footer: {
                Text("На экране «Домой» будет видна только подпись. Если оставить её пустой, появится номер привычки.")
            }.disabled(!tracking)
            if let item {
                Section {
                    Button("Удалить из списка", role: .destructive) { pendingRemoval = item.habit }
                }
                let history = model.state.days.filter { $0.actionID == item.id && $0.count > 0 }.sorted { $0.day > $1.day }
                Section("История") {
                    ForEach(history, id: \.day) { day in
                        LabeledContent(CycleCalendar.label(day.day, format: "d MMM yyyy"), value: "\(day.count)")
                    }
                }
            }
        }
        .modifier(ActionRemovalDialog(model: model, pending: $pendingRemoval, onRemoved: { dismiss() }))
        .navigationTitle(item == nil ? "Новая привычка" : "Настройки привычки")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            name = item?.habit.name ?? ""
            alias = item?.alias ?? ""
            visible = item?.habit.hideFromWidget != true
            tracking = item?.habit.archived != true
        }
        .toolbar {
            if item == nil { ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") {
                    let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    let label = alias.trimmingCharacters(in: .whitespacesAndNewlines)
                    if model.change({ state in
                        var action = item?.habit ?? CycleAction(name: clean, legacyNegative: true,
                            targets: [.init(from: CycleCalendar.week(Date()), count: 1)])
                        action.name = clean
                        action.archived = !tracking
                        action.hideFromWidget = !visible
                        action.widgetAlias = label.isEmpty ? nil : label
                        if let i = state.actions.firstIndex(where: { $0.id == action.id }) {
                            guard state.actions[i].removedOn == nil else { throw PlanError.conflict }
                            state.actions[i] = action
                        } else if item == nil { state.actions.append(action) }
                        else { throw PlanError.conflict }
                    }) { dismiss() }
                }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }
}

struct AttentionHistory: View {
    @ObservedObject var model: CycleViewModel
    @State private var mode = 0
    @State private var date = Date()
    private var period: DateInterval {
        if mode == 1, let month = CycleCalendar.calendar.dateInterval(of: .month, for: date) { return month }
        if mode == 2 {
            let cycle = model.state.cycles.first { $0.contains(date) } ?? model.state.currentCycle
            return DateInterval(start: cycle.start, end: cycle.end)
        }
        let start = CycleCalendar.week(date)
        return DateInterval(start: start, end: CycleCalendar.adding(7, to: start))
    }
    var body: some View {
        List {
            Picker("Период", selection: $mode) {
                Text("Неделя").tag(0)
                Text("Месяц").tag(1)
                Text("12 недель").tag(2)
            }.pickerStyle(.segmented)
            if mode != 2 {
                DatePicker("Дата", selection: $date, in: ...Date(), displayedComponents: .date)
            } else if model.state.cycles.count > 1 {
                Picker("Цикл", selection: Binding(get: { period.start }, set: { date = $0 })) {
                    ForEach(model.state.cycles) { cycle in
                        Text(CycleCalendar.label(cycle.start, format: "d MMM yyyy")).tag(cycle.start)
                    }
                }
            }
            Text("\(CycleCalendar.label(period.start)) – \(CycleCalendar.label(CycleCalendar.adding(-1, to: period.end), format: "d MMM yyyy"))")
                .foregroundStyle(.secondary)
            AttentionSections(state: model.state, start: period.start, end: period.end, showEmpty: true)
        }.navigationTitle("Статистика").environment(\.timeZone, CycleCalendar.calendar.timeZone)
    }
}

struct AttentionSections: View {
    let state: CycleState
    let start: Date
    let end: Date
    var showEmpty = false

    var body: some View {
        let rows = state.usage?.ranking(from: start, to: end) ?? []
        let maximum = max(1, rows.first?.seconds ?? 0)
        if showEmpty || !rows.isEmpty {
            Section {
                if rows.isEmpty { Text("За этот период замеров нет.").foregroundStyle(.secondary) }
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: 5) {
                        LabeledContent {
                            Text(UsageRank.label(row.seconds)).monospacedDigit().foregroundStyle(.primary)
                        } label: {
                            Label(row.source.name, systemImage: row.source.website ? "globe" : "app")
                        }
                        ProgressView(value: Double(row.seconds), total: Double(maximum))
                        Text("Дней с данными · \(row.days)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: { Text("Время в приложениях и на сайтах") } footer: {
                Text("Самая длинная полоска показывает, где ты провёл больше всего времени.")
            }
        }
        let incidents = state.actions.filter { $0.legacyNegative && state.count($0.id, from: start, to: end) > 0 }
        if showEmpty || !incidents.isEmpty {
            Section("Вредные привычки") {
                if incidents.isEmpty { Text("За этот период отметок нет.").foregroundStyle(.secondary) }
                ForEach(incidents) { action in
                    let days = state.days.filter { $0.actionID == action.id && $0.day >= start && $0.day < end && $0.count > 0 }
                    LabeledContent(action.name, value: "\(days.reduce(0) { $0 + $1.count }) раз · дней \(days.count)")
                }
            }
        }
    }
}
