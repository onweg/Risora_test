import SwiftUI

struct CycleComparisonView: View {
    @ObservedObject var model: CycleViewModel
    var body: some View {
        List {
            ForEach(model.state.cycles.sorted { $0.start > $1.start }) { cycle in
                Section("\(CycleCalendar.label(cycle.start, format: "d MMM yyyy")) — \(CycleCalendar.label(cycle.lastDay))") {
                    Text(Date() >= cycle.end ? "Завершён" : "Текущий цикл").foregroundStyle(.secondary)
                    ForEach(model.state.actions.filter { !$0.legacyNegative &&
                        model.state.count($0.id, from: cycle.start, to: cycle.end) > 0 }) { action in
                        LabeledContent(action.name, value: String(model.state.count(action.id, from: cycle.start, to: cycle.end)))
                    }
                    let money = model.state.money.filter { cycle.contains($0.date) }
                    LabeledContent("Доход", value: MoneyAmount.label(money.filter { $0.kopecks > 0 }.reduce(0) { $0 + $1.kopecks }))
                    LabeledContent("Расход", value: MoneyAmount.label(-money.filter { $0.kopecks < 0 }.reduce(0) { $0 + $1.kopecks }))
                    let count = model.state.reviews.filter { cycle.contains($0.week) && (!$0.text.isEmpty || $0.audioFile != nil) }.count
                    LabeledContent("Записи в дневнике", value: String(count))
                }
            }
        }.navigationTitle("Мои циклы")
    }
}
