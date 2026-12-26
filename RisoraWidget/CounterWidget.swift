import SwiftUI
import WidgetKit
import AppIntents

struct ChangeIncidentIntent: AppIntent {
    static var title: LocalizedStringResource = "Изменить счётчик привычки"
    static var openAppWhenRun = false
    static var isDiscoverable = false
    @Parameter(title: "Привычка") var habit: String
    @Parameter(title: "День") var day: Date
    @Parameter(title: "Было") var expected: Int
    @Parameter(title: "Изменение") var delta: Int

    init() {}
    init(_ item: HabitCounter, day: Date, delta: Int) {
        habit = item.id.uuidString
        expected = item.count
        self.day = day
        self.delta = delta
    }

    func perform() async throws -> some IntentResult {
        defer { WidgetCenter.shared.reloadTimelines(ofKind: "CounterWidget") }
        guard let id = UUID(uuidString: habit) else { return .result() }
        try CycleStore.shared().update {
            try $0.changeIncident(id: id, day: day, expected: expected, delta: delta)
        }
        return .result()
    }
}

struct CounterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CounterWidget", provider: CycleWidgetProvider(counters: true)) {
            CounterWidgetView(entry: $0)
        }
        .configurationDisplayName("Самоконтроль")
        .description("Отметить случай или отменить нажатие. Подписи меняются в разделе «Вредные привычки».")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

private struct CounterWidgetView: View {
    let entry: CycleWidgetEntry
    var body: some View {
        let items = entry.state.counters(on: entry.date).filter { !$0.habit.archived && $0.habit.hideFromWidget != true }
        let page = ChecklistPage(items: items, size: entry.pageSize, requested: entry.selectedPage)
        VStack(spacing: 0) {
            HStack {
                Text("Самоконтроль").font(.headline)
                Spacer(minLength: 0)
                if page.total > 1 {
                    arrow(page, -1)
                    Text("\(page.index + 1)/\(page.total)").font(.caption.monospacedDigit())
                    arrow(page, 1)
                } else {
                    Text(CycleCalendar.label(entry.date)).font(.caption).foregroundStyle(.secondary)
                }
            }.frame(height: 34)
            if items.isEmpty {
                Text(entry.unavailable ? "Открой Risora для загрузки" : "Ещё → Вредные привычки → На виджете")
                    .font(.subheadline).foregroundStyle(.secondary)
                Spacer()
            } else {
                ForEach(page.items) { item in
                    HStack(spacing: 8) {
                        Button(intent: ChangeIncidentIntent(item, day: entry.date, delta: 1)) {
                            HStack {
                                Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(.orange)
                                Text(item.alias).font(.subheadline.weight(.medium)).lineLimit(1)
                                Spacer(minLength: 0)
                                Text("\(item.count)").monospacedDigit().bold()
                            }.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
                        }
                        .accessibilityLabel("\(item.alias), добавить один случай")
                        .accessibilityValue("\(item.count)")
                        Button(intent: ChangeIncidentIntent(item, day: entry.date, delta: -1)) {
                            Image(systemName: "minus.circle").font(.title3).foregroundStyle(.secondary)
                                .frame(width: 42).frame(maxHeight: .infinity).contentShape(Rectangle())
                        }.disabled(item.count == 0).accessibilityLabel("\(item.alias), отменить один случай")
                    }
                    .buttonStyle(.plain)
                    .privacySensitive()
                    .overlay(alignment: .top) { Divider() }
                }
                ForEach(page.items.count..<entry.pageSize, id: \.self) { _ in
                    Color.clear.frame(maxHeight: .infinity)
                }
            }
        }
        .padding(.horizontal, 15).padding(.vertical, 7)
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func arrow(_ page: ChecklistPage<HabitCounter>, _ delta: Int) -> some View {
        let index = (page.index + delta + page.total) % page.total
        return Button(intent: ShowTodayPageIntent(day: entry.date, page: index, size: -entry.pageSize)) {
            Image(systemName: delta > 0 ? "chevron.right" : "chevron.left")
                .frame(width: 36, height: 32).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(delta > 0 ? "Дальше" : "Назад")
    }
}
