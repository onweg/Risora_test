import SwiftUI
import CoreData
import AVFoundation
import UniformTypeIdentifiers

struct MoneyView: View {
    @ObservedObject var model: CycleViewModel
    @State private var adding = false
    @State private var editing: MoneyEntry?
    @State private var pendingRemoval: MoneyEntry?
    var body: some View {
        List {
            Section("За текущие 12 недель") {
                let entries = model.state.money.filter { model.state.currentCycle.contains($0.date) }
                let income = entries.filter { $0.kopecks > 0 }.reduce(Int64(0)) { $0 + $1.kopecks }
                let expense = -entries.filter { $0.kopecks < 0 }.reduce(Int64(0)) { $0 + $1.kopecks }
                LabeledContent("Получено", value: MoneyAmount.label(income))
                LabeledContent("Потрачено", value: MoneyAmount.label(expense))
                LabeledContent("Разница", value: MoneyAmount.label(income - expense))
            }
            Section {
                Button { adding = true } label: { Label("Добавить запись", systemImage: "plus") }
            }
            Section("Все записи") {
                ForEach(model.state.money.sorted { $0.date > $1.date }) { entry in
                    Button { editing = entry } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(entry.comment.isEmpty ? (entry.kopecks > 0 ? "Доход" : "Расход") : entry.comment)
                                Text(CycleCalendar.label(entry.date, format: "d MMM yyyy")).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(MoneyAmount.label(entry.kopecks)).foregroundStyle(entry.kopecks > 0 ? .teal : .primary)
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Удалить", role: .destructive) { pendingRemoval = entry }
                    }
                }
            }
        }.navigationTitle("Деньги")
            .confirmationDialog("Удалить запись о деньгах?", isPresented: Binding(
                get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }
            ), titleVisibility: .visible, presenting: pendingRemoval) { entry in
                Button("Удалить", role: .destructive) {
                    model.change { $0.money.removeAll { $0.id == entry.id } }
                }
                Button("Отмена", role: .cancel) {}
            }
            .sheet(isPresented: $adding) { MoneyEditor(model: model, entry: nil) }
            .sheet(item: $editing) { MoneyEditor(model: model, entry: $0) }
    }
}
struct MoneyEditor: View {
    @ObservedObject var model: CycleViewModel
    let entry: MoneyEntry?
    @State private var amount: String
    @State private var income: Bool
    @State private var date: Date
    @State private var comment: String
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss
    init(model: CycleViewModel, entry: MoneyEntry?) {
        self.model = model; self.entry = entry
        _amount = State(initialValue: entry.map { String(format: "%.2f", Double(abs($0.kopecks)) / 100) } ?? "")
        _income = State(initialValue: entry.map { $0.kopecks > 0 } ?? true)
        _date = State(initialValue: entry?.date ?? Date())
        _comment = State(initialValue: entry?.comment ?? "")
    }
    var body: some View {
        NavigationStack {
            Form {
                if let error = model.error { Text(error).font(.caption).foregroundStyle(.red) }
                Picker("Тип", selection: $income) { Text("Доход").tag(true); Text("Расход").tag(false) }.pickerStyle(.segmented)
                TextField("Сумма, ₽", text: $amount).keyboardType(.decimalPad)
                TextField("Комментарий", text: $comment, axis: .vertical)
                DatePicker("Дата", selection: $date, in: ...Date(), displayedComponents: .date)
                if entry != nil { Button("Удалить запись", role: .destructive) { confirmDelete = true } }
            }
            .navigationTitle(entry == nil ? "Денежная запись" : "Изменить запись")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        guard let cents = MoneyAmount.parse(amount) else { return }
                        if model.change({ state in
                            let value = MoneyEntry(id: entry?.id ?? UUID(), date: date, kopecks: income ? cents : -cents, comment: comment)
                            state.money.removeAll { $0.id == value.id }
                            state.money.append(value)
                            if entry == nil, let id = state.preferences.moneyActionID, state.canLog(id, on: date),
                               state.actions.contains(where: { $0.id == id && !$0.archived }) {
                                try state.setCount(max(1, state.count(id, on: date) ?? 0), for: id, on: date)
                            }
                        }) { dismiss() }
                    }.disabled(MoneyAmount.parse(amount) == nil)
                }
            }
            .confirmationDialog("Удалить эту запись?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if model.change({ $0.money.removeAll { $0.id == entry?.id } }) { dismiss() }
                }
            }
        }
    }
}

