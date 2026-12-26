import SwiftUI
import EventKit
import EventKitUI

struct CalendarTodaySection: View {
    @ObservedObject var model: CycleViewModel
    @EnvironmentObject private var calendar: CalendarPlanner
    @State private var selected: CalendarEventRoute?
    var body: some View {
        Section("По календарю") {
            if calendar.connected {
                let day = CycleCalendar.day(Date())
                let events = calendar.events(from: day, to: CycleCalendar.adding(1, to: day))
                if events.isEmpty { Text("На сегодня событий нет.").foregroundStyle(.secondary) }
                ForEach(Array(events.prefix(4))) { event in
                    Button { selected = CalendarEventRoute(event: event) } label: {
                        CalendarEventRow(model: model, event: event)
                    }.buttonStyle(.plain)
                }
                NavigationLink("Недельный план и календарь") { CalendarPlanView(model: model) }
            } else {
                NavigationLink { CalendarPlanView(model: model) } label: {
                    Label("Подключить Apple Календарь", systemImage: "calendar.badge.plus")
                }
            }
        }
        .sheet(item: $selected) { CalendarEventLinkView(model: model, event: $0.event) }
    }
}
struct CalendarEventRoute: Identifiable {
    let id = UUID()
    let event: ScheduledActionEvent
}
struct CalendarEditorRoute: Identifiable {
    let id = UUID()
    let event: EKEvent
    let actionID: UUID?
}
struct CalendarEventRow: View {
    @ObservedObject var model: CycleViewModel
    let event: ScheduledActionEvent
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 2).fill(Color(cgColor: event.event.calendar.cgColor)).frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title).foregroundStyle(.primary)
                Text(event.timeLabel).font(.subheadline).foregroundStyle(.secondary)
                if let link = model.state.calendarPlan?.link(for: event.reference),
                   let action = model.state.actions.first(where: { $0.id == link.actionID }) {
                    Label(action.name, systemImage: "link").font(.caption).foregroundStyle(.teal)
                } else if let id = model.state.calendarPlan?.suggestedActionID(for: event.reference, title: event.title),
                          let action = model.state.actions.first(where: { $0.id == id && !$0.archived }) {
                    Label("Подтвердить связь: \(action.name)", systemImage: "questionmark.circle")
                        .font(.caption).foregroundStyle(.orange)
                } else { Text("Связать с действием").font(.caption).foregroundStyle(.teal) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }.fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(model.state.calendarPlan?.link(for: event.reference) == nil ? "unlinkedCalendarEvent" : "linkedCalendarEvent")
    }
}

struct CalendarPlanView: View {
    @ObservedObject var model: CycleViewModel
    @EnvironmentObject private var calendar: CalendarPlanner
    @State private var weekDate: Date
    @State private var selectedEvent: CalendarEventRoute?
    @State private var selectedAction: CycleAction?
    @State private var adding = false
    @State private var settings = false
    init(model: CycleViewModel, week: Date = Date()) {
        self.model = model
        _weekDate = State(initialValue: week)
    }
    private var week: Date { CycleCalendar.week(weekDate) }
    var body: some View {
        List {
            if let plan = model.state.plan(on: week) {
                NavigationLink("Цель и расписание недели") { PlanBrowser(model: model, start: plan.start) }
            }
            if !calendar.connected {
                Section {
                    Text("В Risora — что сделать за неделю. В Календаре — когда и во сколько.")
                    Button { Task { await model.connectCalendar() } } label: {
                        Label("Подключить Apple Календарь", systemImage: "calendar.badge.plus")
                    }.disabled(calendar.requesting).accessibilityIdentifier("connectCalendar")
                    if calendar.requesting { ProgressView() }
                    if let message = calendar.message { Text(message).font(.caption).foregroundStyle(.secondary) }
                    if calendar.access == .denied || calendar.access == .writeOnly {
                        Link("Открыть настройки iPhone", destination: URL(string: UIApplication.openSettingsURLString)!)
                    }
                    Text("Ты выберешь нужные календари и свяжешь готовые события с действиями. Отметки выполнения остаются в Risora.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Section {
                    DatePicker("Неделя", selection: $weekDate, displayedComponents: .date)
                    Text("\(CycleCalendar.label(week)) — \(CycleCalendar.label(CycleCalendar.adding(6, to: week)))")
                        .font(.headline)
                    Text("Время по Москве").font(.caption).foregroundStyle(.secondary)
                }
                Section("Что сделать") {
                    ForEach(model.state.pinned.filter { !$0.legacyNegative }) { planRow($0) }
                    let others = model.state.actions.filter { !$0.archived && !$0.legacyNegative && !model.state.pinnedIDs.contains($0.id) }
                    if !others.isEmpty {
                        DisclosureGroup(model.state.pinned.isEmpty ? "Мои действия" : "Остальные действия") {
                            ForEach(others) { planRow($0) }
                        }
                    }
                    if model.state.actions.allSatisfy({ $0.archived || $0.legacyNegative }) {
                        NavigationLink("Создать действие") { ActionsView(model: model) }
                    }
                    let needsConfirmation = calendar.events(from: week, to: CycleCalendar.adding(7, to: week)).contains {
                        model.state.calendarPlan?.suggestedActionID(for: $0.reference, title: $0.title) != nil
                    }
                    if needsConfirmation {
                        Label("У некоторых событий нужно подтвердить связь с действием — они отмечены ниже.", systemImage: "link")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    Text("Событие — это план. Выполнение отмечай отдельно в действиях.").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(0..<7, id: \.self) { offset in
                    let day = CycleCalendar.adding(offset, to: week)
                    let events = calendar.events(from: day, to: CycleCalendar.adding(1, to: day))
                    if !events.isEmpty {
                        Section(CycleCalendar.label(day, format: "EEEE, d MMM")) {
                            ForEach(events) { event in
                                Button { selectedEvent = CalendarEventRoute(event: event) } label: {
                                    CalendarEventRow(model: model, event: event)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                if calendar.events(from: week, to: CycleCalendar.adding(7, to: week)).isEmpty {
                    Section { Text("На эту неделю событий нет. Можно выбрать другие календари или добавить время для действия.").foregroundStyle(.secondary) }
                }
            }
        }
        .navigationTitle("План недели")
        .environment(\.timeZone, CycleCalendar.calendar.timeZone)
        .environment(\.calendar, CycleCalendar.calendar)
        .toolbar {
            if calendar.connected {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { settings = true } label: { Image(systemName: "line.3.horizontal.decrease.circle") }
                        .accessibilityLabel("Выбрать календари")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Запланировать действие")
                }
            }
        }
        .onAppear { calendar.showWeek(week) }
        .onChange(of: weekDate) { _, value in calendar.showWeek(value) }
        .sheet(item: $selectedEvent) { CalendarEventLinkView(model: model, event: $0.event) }
        .sheet(item: $selectedAction) { CalendarActionScheduler(model: model, action: $0, week: week) }
        .sheet(isPresented: $settings) { CalendarSettingsView(model: model) }
        .sheet(isPresented: $adding) {
            NavigationStack {
                List(model.state.actions.filter { !$0.archived && !$0.legacyNegative }) { action in
                    NavigationLink(action.name) { CalendarActionSchedulerContent(model: model, action: action, week: week) }
                }.navigationTitle("Для какого действия?")
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { adding = false } } }
            }
        }
    }
    private func planRow(_ action: CycleAction) -> some View {
        let planned = calendar.plannedCount(actionID: action.id, from: week, to: CycleCalendar.adding(7, to: week), plan: model.state.calendarPlan)
        let done = model.state.count(action.id, from: week, to: CycleCalendar.adding(7, to: week))
        return Button { selectedAction = action } label: {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(action.name).foregroundStyle(.primary)
                    if let rule = action.rule(on: week) {
                        Text(rule.daysLabel).font(.caption).foregroundStyle(.teal)
                    }
                    Text("Сделано \(done) / \(action.target(on: week)) · в календаре \(planned)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "calendar.badge.plus").foregroundStyle(.teal)
            }
        }.buttonStyle(.plain)
    }
}

struct CalendarActionScheduler: View {
    @ObservedObject var model: CycleViewModel
    let action: CycleAction
    let week: Date
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            CalendarActionSchedulerContent(model: model, action: action, week: week)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
        }
    }
}
struct CalendarActionSchedulerContent: View {
    @ObservedObject var model: CycleViewModel
    let action: CycleAction
    let week: Date
    @EnvironmentObject private var calendar: CalendarPlanner
    @State private var selected: CalendarEventRoute?
    @State private var editor: CalendarEditorRoute?
    var body: some View {
        List {
            Section {
                Button {
                    editor = CalendarEditorRoute(event: calendar.newEvent(title: action.name, on: max(week, CycleCalendar.day(Date()))), actionID: action.id)
                } label: { Label("Создать событие в Календаре", systemImage: "plus") }
                Text("Задай время и при необходимости повторение в обычном редакторе Apple.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Или выбрать существующее событие") {
                ForEach(calendar.events(from: week, to: CycleCalendar.adding(7, to: week))) { event in
                    Button { selected = CalendarEventRoute(event: event) } label: { CalendarEventRow(model: model, event: event) }
                        .buttonStyle(.plain)
                }
            }
        }.navigationTitle(action.name)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $selected) { CalendarEventLinkView(model: model, event: $0.event, suggestedActionID: action.id) }
            .sheet(item: $editor) { route in
                AppleEventEditor(store: calendar.eventStore, event: route.event) { saved in
                    if let saved { _ = model.linkCalendarEvent(saved, to: action.id, wholeSeries: saved.repeating) }
                    calendar.refresh(plan: model.state.calendarPlan, cycle: model.state.currentCycle)
                    editor = nil
                }.ignoresSafeArea()
            }
    }
}

struct CalendarEventLinkView: View {
    @ObservedObject var model: CycleViewModel
    let event: ScheduledActionEvent
    @EnvironmentObject private var calendar: CalendarPlanner
    @Environment(\.dismiss) private var dismiss
    @State private var actionID: UUID?
    @State private var wholeSeries: Bool
    @State private var editing = false
    @State private var unlinking = false
    private var existing: CalendarActionLink? { model.state.calendarPlan?.link(for: event.reference) }
    init(model: CycleViewModel, event: ScheduledActionEvent, suggestedActionID: UUID? = nil) {
        self.model = model; self.event = event
        let link = model.state.calendarPlan?.link(for: event.reference)
        _actionID = State(initialValue: suggestedActionID ?? link?.actionID ?? model.state.calendarPlan?.suggestedActionID(for: event.reference, title: event.title))
        _wholeSeries = State(initialValue: link?.wholeSeries ?? event.canLinkSeries)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(event.title).font(.headline)
                    Text("\(CycleCalendar.label(event.start, format: "d MMM yyyy")) · \(event.timeLabel)")
                    Text(event.event.calendar.title).font(.caption).foregroundStyle(.secondary)
                    if event.event.calendar.allowsContentModifications {
                        Button("Изменить или удалить событие в Календаре") { editing = true }
                    }
                }
                Section("Связь с действием") {
                    if existing == nil, model.state.calendarPlan?.suggestedActionID(for: event.reference, title: event.title) != nil {
                        Text("Нашлось похожее событие. Проверь действие и сохрани связь.").font(.caption).foregroundStyle(.secondary)
                    }
                    Picker("Действие", selection: $actionID) {
                        Text("Выбрать").tag(nil as UUID?)
                        ForEach(model.state.actions.filter { !$0.archived && !$0.legacyNegative || $0.id == existing?.actionID }) {
                            Text($0.name).tag(Optional($0.id))
                        }
                    }
                    if event.canLinkSeries { Toggle("Для всей повторяющейся серии", isOn: $wholeSeries) }
                    Text("Связь нужна для недельного плана. Событие не считается выполненным автоматически.").font(.caption).foregroundStyle(.secondary)
                    Button("Сохранить связь") {
                        if let actionID, model.linkCalendarEvent(event, to: actionID, wholeSeries: wholeSeries) { dismiss() }
                    }.disabled(actionID == nil)
                    if let existing {
                        Button(existing.wholeSeries ? "Отвязать всю серию" : "Убрать связь", role: .destructive) { unlinking = true }
                    }
                    if let error = model.error { Text(error).font(.caption).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Событие и действие")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } } }
            .confirmationDialog("Убрать связь с действием?", isPresented: $unlinking, titleVisibility: .visible) {
                Button("Убрать связь", role: .destructive) {
                    if let id = existing?.id, model.change({ $0.calendarPlan?.links.removeAll { $0.id == id } }) { dismiss() }
                }
            } message: { Text("События останутся в Календаре, а отметки выполнения — в Risora.") }
            .sheet(isPresented: $editing) {
                AppleEventEditor(store: calendar.eventStore, event: event.event) { saved in
                    if let saved, let existing {
                        _ = model.linkCalendarEvent(saved, to: existing.actionID, wholeSeries: existing.wholeSeries)
                    }
                    calendar.refresh(plan: model.state.calendarPlan, cycle: model.state.currentCycle)
                    editing = false
                    dismiss()
                }.ignoresSafeArea()
            }
        }
    }
}

struct CalendarSettingsView: View {
    @ObservedObject var model: CycleViewModel
    @EnvironmentObject private var calendar: CalendarPlanner
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("Показывать события") {
                    ForEach(calendar.calendars, id: \.calendarIdentifier) { item in
                        Toggle(isOn: Binding(get: {
                            model.state.calendarPlan?.selectedCalendarIDs?.contains(item.calendarIdentifier) ?? true
                        }, set: { enabled in
                            model.change { state in
                                var ids = state.calendarPlan?.selectedCalendarIDs ?? calendar.calendars.map(\.calendarIdentifier)
                                ids.removeAll { $0 == item.calendarIdentifier }
                                if enabled { ids.append(item.calendarIdentifier) }
                                state.calendarPlan?.selectedCalendarIDs = ids
                            }
                        })) {
                            VStack(alignment: .leading) {
                                Text(item.title)
                                Text(item.source.title).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section {
                    Button("Отключить календарь в Risora") {
                        if model.change({ $0.calendarPlan?.enabled = false }) { dismiss() }
                    }
                    Text("Отключение сохраняет твои связи и историю. События Календаря не меняются.").font(.caption).foregroundStyle(.secondary)
                }
            }.navigationTitle("Мои календари")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
    }
}

struct AppleEventEditor: UIViewControllerRepresentable {
    let store: EKEventStore
    let event: EKEvent
    let completed: (ScheduledActionEvent?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(completed: completed) }
    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = event
        controller.editViewDelegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}
    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let completed: (ScheduledActionEvent?) -> Void
        init(completed: @escaping (ScheduledActionEvent?) -> Void) { self.completed = completed }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            if action == .saved, let event = controller.event, !event.calendarItemIdentifier.isEmpty, event.calendar != nil {
                completed(ScheduledActionEvent(event))
            } else { completed(nil) }
        }
    }
}
