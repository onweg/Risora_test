import SwiftUI
import CoreData
import AVFoundation
import UniformTypeIdentifiers

struct ActionRemovalDialog: ViewModifier {
    @ObservedObject var model: CycleViewModel
    @Binding var pending: CycleAction?
    var onRemoved: () -> Void = {}

    func body(content: Content) -> some View {
        content.confirmationDialog("Удалить «\(pending?.name ?? "")»?", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        ), titleVisibility: .visible, presenting: pending) { action in
            Button("Удалить", role: .destructive) {
                if model.change({ $0.removeAction(action.id) }) { onRemoved() }
            }
            Button("Отмена", role: .cancel) {}
        } message: { action in
            Text(action.legacyNegative
                ? "Привычка исчезнет из списка и виджета. Прошлые отметки останутся в отчётах."
                : "Действие исчезнет из списка, виджета и будущего плана. Прошлые отметки, заметки и события в Календаре сохранятся.")
        }
    }
}

struct ActionCounterRow: View {
    @ObservedObject var model: CycleViewModel
    let action: CycleAction
    let date: Date
    @State private var editing = false
    @State private var comment: ReviewRoute?
    private func dictate(_ number: Int) {
        if let id = model.newComment(action: action, date: date, number: number) {
            comment = ReviewRoute(id: id)
        }
    }
    var body: some View {
        let count = model.state.count(action.id, on: date)
        let week = CycleCalendar.week(date)
        let total = model.state.count(action.id, from: week, to: CycleCalendar.adding(7, to: week))
        let editable = model.state.canLog(action.id, on: date)
        let rule = action.rule(on: date)
        let due = rule?.due(on: date) ?? 0
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(action.name)
                if let rule {
                    let done = count ?? 0
                    Text("Неделя \(total)/\(rule.count) · \(rule.daysLabel)").font(.caption).foregroundStyle(.secondary)
                    if due > 0 {
                        let missed = CycleCalendar.day(date) < CycleCalendar.day(Date()) && done < due
                        Text(missed ? "Пропуск · \(done)/\(due)" : "За день \(done)/\(due)")
                            .font(.caption).foregroundStyle(missed ? Color.red : done >= due ? Color.green : Color.teal)
                    } else if let count {
                        Text("За день \(count)").font(.caption).foregroundStyle(.secondary)
                    } else if rule.daily != nil {
                        Text("Вне расписания").font(.caption).foregroundStyle(.secondary)
                    }
                } else if let start = action.targets.map(\.from).min() {
                    Text("Старт \(CycleCalendar.label(start))").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
            if let count, count > 0 {
                Button { dictate(count) } label: {
                    Image(systemName: "mic.fill").frame(width: 36, height: 44)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Комментарий голосом · \(action.name)")
            }
            Button { model.increment(action.id, on: date) } label: {
                Image(systemName: !editable ? "lock" : (count ?? 0) >= max(1, due) ? "checkmark.circle.fill" : "plus.circle")
                    .font(.title2).frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .disabled(!editable)
            .accessibilityLabel("\(action.name): добавить выполнение")
            Menu {
                if let count, count > 1 {
                    Menu("Комментарий к занятию") {
                        ForEach(1...count, id: \.self) { number in
                            Button("Занятие №\(number)") { dictate(number) }
                        }
                    }
                }
                Button("Настроить действие") { editing = true }
                if editable {
                if let count, count > 0 {
                    Button("Убрать одно выполнение") { model.change { try $0.setCount(count - 1, for: action.id, on: date) } }
                }
                Button("Отметить: не делал") { model.change { try $0.setCount(0, for: action.id, on: date) } }
                Button("Убрать отметку") { model.change { try $0.setCount(nil, for: action.id, on: date) } }
                }
            } label: { Image(systemName: "ellipsis").frame(width: 32, height: 44) }
            .accessibilityLabel("Изменить отметку: \(action.name)")
        }
        .sheet(item: $comment) { ReviewEditor(model: model, id: $0.id, autoRecord: true) }
        .sheet(isPresented: $editing) { ActionEditor(model: model, action: action) }
    }
}

struct ActionsView: View {
    @ObservedObject var model: CycleViewModel
    @State private var date = Date()
    @State private var editing: CycleAction?
    @State private var adding = false
    @State private var pendingRemoval: CycleAction?
    var body: some View {
        List {
            Section {
                DatePicker("День", selection: $date, in: ...Date(), displayedComponents: .date)
            }
            Section("На главном экране и в виджете") {
                ForEach(model.state.pinned) { action in row(action) }
                .onMove { from, to in model.change { $0.pinnedIDs.move(fromOffsets: from, toOffset: to) } }
                if model.state.pinned.isEmpty { Text("Закрепи нужные действия в их настройках.").foregroundStyle(.secondary) }
            }
            Section("Остальные") {
                ForEach(model.state.actions.filter { !$0.archived && !$0.legacyNegative && !model.state.pinnedIDs.contains($0.id) }) { action in row(action) }
            }
            Section {
                Button { adding = true } label: { Label("Создать действие", systemImage: "plus") }
                    .accessibilityIdentifier("addAction")
                NavigationLink("Скрытые действия") { ActionArchiveView(model: model) }
            }
        }
        .modifier(ActionRemovalDialog(model: model, pending: $pendingRemoval))
        .navigationTitle("Мои действия")
        .toolbar { EditButton() }
        .sheet(isPresented: $adding) { ActionEditor(model: model, action: nil) }
        .sheet(item: $editing) { ActionEditor(model: model, action: $0) }
    }
    private func row(_ action: CycleAction) -> some View {
        ActionCounterRow(model: model, action: action, date: date)
            .swipeActions(edge: .leading) { Button("Изменить") { editing = action }.tint(.teal) }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Удалить", role: .destructive) { pendingRemoval = action }
                Button("Скрыть") {
                    model.change { state in
                        if let i = state.actions.firstIndex(where: { $0.id == action.id }) { state.actions[i].archived = true }
                        state.pinnedIDs.removeAll { $0 == action.id }
                        if state.preferences.moneyActionID == action.id { state.preferences.moneyActionID = nil }
                    }
                }.tint(.orange)
            }
            .contextMenu { Button("Настроить действие") { editing = action } }
    }
}
struct ActionEditor: View {
    @ObservedObject var model: CycleViewModel
    let action: CycleAction?
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var target: Int
    @State private var pendingRemoval: CycleAction?
    @State private var pinned: Bool
    init(model: CycleViewModel, action: CycleAction?) {
        self.model = model; self.action = action
        _name = State(initialValue: action?.name ?? "")
        _target = State(initialValue: max(1, action?.target(on: Date()) ?? 3))
        _pinned = State(initialValue: action.map { model.state.pinnedIDs.contains($0.id) } ?? (model.state.pinnedIDs.count < 3))
    }
    var body: some View {
        NavigationStack {
            Form {
                if let error = model.error { Text(error).font(.caption).foregroundStyle(.red) }
                TextField("Название действия", text: $name).accessibilityIdentifier("actionName")
                if let action, let next = model.state.planWeeks?.first(where: {
                    $0.start >= CycleCalendar.week(Date()) && $0.actionIDs.contains(action.id)
                }) {
                    NavigationLink("Дни и частота в плане") { PlanBrowser(model: model, start: next.start) }
                } else {
                    Stepper("\(target) раз в неделю", value: $target, in: 1...1000)
                }
                Toggle("На главном экране", isOn: $pinned)
                Text("До трёх действий. Цель меняется с текущей недели; прошлая история остаётся.")
                    .font(.caption).foregroundStyle(.secondary)
                if let action {
                    Section {
                        Button("Удалить из списка", role: .destructive) { pendingRemoval = action }
                    }
                }
            }
            .modifier(ActionRemovalDialog(model: model, pending: $pendingRemoval, onRemoved: { dismiss() }))
            .navigationTitle(action == nil ? "Новое действие" : "Настройка действия")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        if model.saveAction(id: action?.id, name: name, target: target, pinned: pinned) { dismiss() }
                    }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
struct ActionArchiveView: View {
    @State private var pendingRemoval: CycleAction?
    @ObservedObject var model: CycleViewModel
    var body: some View {
        List(model.state.actions.filter { $0.archived && !$0.legacyNegative && $0.removedOn == nil }) { action in
            VStack(alignment: .leading, spacing: 6) {
                Text(action.name)
                Button("Вернуть в список") {
                    model.change { state in
                        if let i = state.actions.firstIndex(where: { $0.id == action.id }) { state.actions[i].archived = false }
                    }
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Удалить", role: .destructive) { pendingRemoval = action }
            }
        }
        .modifier(ActionRemovalDialog(model: model, pending: $pendingRemoval))
        .navigationTitle("Скрытые действия")
    }
}

