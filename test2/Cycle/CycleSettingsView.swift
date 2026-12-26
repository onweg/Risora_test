import SwiftUI
import CoreData
import AVFoundation
import UniformTypeIdentifiers

struct CycleSettingsView: View {
    @ObservedObject var model: CycleViewModel
    @State private var document: BackupDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var pendingRestore: Data?
    @State private var confirmRestore = false
    @State private var confirmCycle = false
    var body: some View {
        List {
            Section {
                NavigationLink("План недели и календарь") { CalendarPlanView(model: model) }
                NavigationLink("Мои действия") { ActionsView(model: model) }
                NavigationLink("Вредные привычки") { CounterListView(model: model) }
                NavigationLink("Экранное время") { UsageView(model: model) }
                NavigationLink("Статистика") { AttentionHistory(model: model) }
                NavigationLink("Деньги") { MoneyView(model: model) }
                NavigationLink("Дневник") { ReviewHistoryView(model: model) }
                NavigationLink("Старая история") { LegacyHistoryView(model: model) }
            }
            Section("Как удобно тебе") {
                Toggle("Короткое напоминание на главном", isOn: Binding(get: { model.state.preferences.showPhrase }, set: { value in
                    model.change { $0.preferences.showPhrase = value }
                }))
                NavigationLink("Сохранённые напоминания") {
                    List(model.state.preferences.favoritePhrases, id: \.self) { phrase in
                        Text(phrase)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button("Удалить", role: .destructive) {
                                    model.change { $0.preferences.favoritePhrases.removeAll { $0 == phrase } }
                                }
                            }
                    }.navigationTitle("Для себя")
                }
                Picker("При записи денег отмечать", selection: Binding(get: { model.state.preferences.moneyActionID }, set: { value in
                    model.change { $0.preferences.moneyActionID = value }
                })) {
                    Text("Ничего").tag(nil as UUID?)
                    ForEach(model.state.actions.filter { !$0.archived && !$0.legacyNegative }) { Text($0.name).tag(Optional($0.id)) }
                }
                Text("Выбранное действие отмечается один раз за день, независимо от количества денежных записей.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Данные") {
                Button("Сохранить резервную копию") { document = model.export(); exporting = document != nil }
                Button("Восстановить из копии") { importing = true }
                Text("Копия содержит действия, отметки, циклы, денежные записи, дневник с аудио, привычки и замеры времени. Старая база Risora хранится отдельно на устройстве.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Циклы") {
                Text("Текущий цикл завершится \(CycleCalendar.label(model.state.currentCycle.lastDay, format: "d MMM yyyy")). Пропуски не сдвигают эту дату.")
                if Date() >= model.state.currentCycle.end {
                    Button("Начать следующие 12 недель") { confirmCycle = true }
                }
            }
        }
        .navigationTitle("Ещё")
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: "Risora-\(CycleCalendar.label(Date(), format: "yyyy-MM-dd"))") { result in
            if case .failure(let error) = result { model.error = error.localizedDescription }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                let archive = try JSONDecoder().decode(CycleArchive.self, from: data)
                try archive.state.validate()
                pendingRestore = data
                confirmRestore = true
            } catch { model.error = error.localizedDescription }
        }
        .confirmationDialog("Заменить текущие записи данными из копии?", isPresented: $confirmRestore, titleVisibility: .visible) {
            Button("Восстановить", role: .destructive) { if let data = pendingRestore { model.restore(data) }; pendingRestore = nil }
            Button("Отмена", role: .cancel) { pendingRestore = nil }
        } message: { Text("Перед заменой приложение сохранит предыдущие данные в своём хранилище.") }
        .confirmationDialog("Начать цикл с \(CycleCalendar.label(model.state.currentCycle.end))?", isPresented: $confirmCycle, titleVisibility: .visible) {
            Button("Начать") { model.change { $0.cycles.append(TwelveWeekCycle(start: $0.currentCycle.end)) } }
        } message: { Text("Итоги предыдущего цикла останутся в разделе «12 недель».") }
    }
}
