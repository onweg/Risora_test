import SwiftUI
import CoreData
import AVFoundation
import UniformTypeIdentifiers

struct LegacyHistoryView: View {
    @ObservedObject var model: CycleViewModel
    @State private var goals: [Goal] = []
    var body: some View {
        List {
            Section {
                Text("Прежняя база сохранена. Старые отметки перенесены в действия; штрафы больше не начисляются.")
                NavigationLink("Посмотреть отметки по датам") { ActionsView(model: model) }
                NavigationLink("Скрытые действия") { ActionArchiveView(model: model) }
            }
            Section("Прежние цели") {
                ForEach(goals, id: \.objectID) { goal in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(goal.title ?? "Цель")
                        if let motivation = goal.motivation { Text(motivation).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
            Section("Все сохранённые отметки") {
                ForEach(model.state.actions.filter { $0.removedOn == nil }) { action in
                    LabeledContent(action.name, value: String(model.state.days.filter { $0.actionID == action.id }.reduce(0) { $0 + $1.count }))
                }
            }
        }.navigationTitle("История")
            .task {
                do { goals = try model.context.fetch(Goal.fetchRequest()) as [Goal] }
                catch { model.error = error.localizedDescription }
            }
    }
}
