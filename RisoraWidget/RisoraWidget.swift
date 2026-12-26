import SwiftUI
import WidgetKit

struct CycleWidgetEntry: TimelineEntry {
    let date: Date
    let state: CycleState
    var unavailable = false
    var pageSize = 3
    var selectedPage = 0
}
struct CycleWidgetProvider: TimelineProvider {
    var counters = false
    func placeholder(in context: Context) -> CycleWidgetEntry { CycleWidgetEntry(date: Date(), state: CycleState()) }
    func getSnapshot(in context: Context, completion: @escaping (CycleWidgetEntry) -> Void) { completion(entry(in: context)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<CycleWidgetEntry>) -> Void) {
        let current = entry(in: context)
        let midnight = CycleCalendar.adding(1, to: CycleCalendar.day(current.date))
        let refresh = min(midnight, current.date.addingTimeInterval(1800))
        completion(Timeline(entries: [current], policy: .after(refresh)))
    }
    private func entry(in context: Context) -> CycleWidgetEntry {
        let now = Date()
        let size = context.family == .systemLarge ? 7 : 3
        do {
            return CycleWidgetEntry(date: now, state: try CycleStore.shared().read(), pageSize: size,
                                    selectedPage: TodayPage.read(from: .standard, day: now, size: counters ? -size : size))
        }
        catch { return CycleWidgetEntry(date: Date(), state: CycleState(), unavailable: true) }
    }
}
struct TodayWidgetView: View {
    let entry: CycleWidgetEntry

    var body: some View {
        let items = entry.state.todayChecklist(on: entry.date)
        let page = TodayPage(items: items, size: entry.pageSize, requested: entry.selectedPage)
        let scheduled = items.filter { $0.due > 0 }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text("Сегодня").font(.headline)
                if !scheduled.isEmpty {
                    let done = scheduled.filter(\.done).count
                    Text("\(done)/\(scheduled.count)")
                        .font(.caption.bold()).monospacedDigit()
                        .foregroundStyle(.teal)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(.teal.opacity(0.13), in: Capsule())
                        .accessibilityLabel("По расписанию выполнено \(done) из \(scheduled.count)")
                }
                Spacer(minLength: 0)
                if page.total > 1 {
                    arrow(page, forward: false)
                    Text("\(page.index + 1)/\(page.total)")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        .accessibilityLabel("Страница \(page.index + 1) из \(page.total)")
                    arrow(page, forward: true)
                } else {
                    Text(CycleCalendar.label(entry.date)).font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(height: entry.pageSize == 3 ? 34 : 40)

            if entry.unavailable || !entry.state.legacyImported {
                Link("Открыть Risora для загрузки записей", destination: URL(string: "risora://today")!)
                    .font(.subheadline)
            } else if items.isEmpty {
                Text("На сегодня дел нет").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(page.items) { item in
                    row(item)
                        .frame(maxHeight: .infinity)
                        .overlay(alignment: .top) { Divider().opacity(0.55) }
                }
                if page.items.count < entry.pageSize {
                    ForEach(page.items.count..<entry.pageSize, id: \.self) { _ in
                        Color.clear.frame(maxHeight: .infinity)
                    }
                }
            }
        }
        .lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .padding(.horizontal, 15).padding(.vertical, 7)
        .frame(maxHeight: .infinity, alignment: .top)
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(URL(string: "risora://today"))
    }

    private func arrow(_ page: TodayPage, forward: Bool) -> some View {
        let target = (page.index + (forward ? 1 : -1) + page.total) % page.total
        return Button(intent: ShowTodayPageIntent(day: entry.date, page: target, size: entry.pageSize)) {
            Image(systemName: forward ? "chevron.right" : "chevron.left")
                .font(.subheadline.bold()).foregroundStyle(.teal)
                .frame(width: 38, height: 32)
                .background(.teal.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(forward ? "Следующая страница" : "Предыдущая страница")
    }

    private func row(_ item: TodayItem) -> some View {
        HStack(spacing: 0) {
            Button(intent: CompleteCycleActionIntent(item: item, day: entry.date)) {
                HStack(spacing: 9) {
                    Image(systemName: item.done ? "checkmark.circle.fill" : item.count > 0 ? "circle.lefthalf.filled" : "circle")
                        .font(.system(size: 21, weight: .medium))
                        .foregroundStyle(item.count > 0 ? Color.teal : Color.secondary)
                    Text(item.action.name)
                        .font(.subheadline.weight(.medium)).minimumScaleFactor(0.8)
                        .foregroundStyle(item.done ? Color.secondary : Color.primary)
                        .strikethrough(item.done)
                    Spacer(minLength: 0)
                    if item.due > 1 || item.count > 1 {
                        Text("\(item.count)/\(max(1, item.due))")
                    } else if item.flexible {
                        Text("\(item.weeklyTotal)/\(item.weeklyGoal) за нед.")
                    } else if item.due == 0 {
                        Text("Вне плана")
                    }
                }
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.action.name), \(item.done ? "убрать одно выполнение" : "отметить выполнение")")
            .accessibilityValue("\(item.count) из \(max(1, item.due)) за день")
            if item.count > 0 && !item.done {
                Button(intent: CompleteCycleActionIntent(item: item, day: entry.date, undo: true)) {
                    Image(systemName: "minus.circle").foregroundStyle(.secondary)
                        .frame(width: 38).frame(maxHeight: .infinity).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Убрать одно выполнение · \(item.action.name)")
            }
        }
    }
}

struct CycleSummaryWidgetView: View {
    let entry: CycleWidgetEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("МОИ 12 НЕДЕЛЬ").font(.caption2).foregroundStyle(.secondary)
            if entry.unavailable {
                Text("Открой Risora").font(.headline)
            } else {
                Text(entry.state.currentCycle.title(on: entry.date)).font(.headline)
                ProgressView(value: entry.state.currentCycle.elapsed(on: entry.date)).tint(.teal)
                Text("до \(CycleCalendar.label(entry.state.currentCycle.lastDay))").font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Label("Голосовой итог", systemImage: "mic.fill").font(.caption).foregroundStyle(.teal)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(URL(string: "risora://review"))
    }
}
struct RisoraWidget: Widget {
    let kind = "RisoraWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CycleWidgetProvider()) { TodayWidgetView(entry: $0) }
            .configurationDisplayName("Сегодня")
            .description("Отмечай дела и листай список стрелками прямо на экране «Домой».")
            .supportedFamilies([.systemMedium, .systemLarge])
            .contentMarginsDisabled()
    }
}
struct TwelveWeeksWidget: Widget {
    let kind = "TwelveWeeksWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CycleWidgetProvider()) { CycleSummaryWidgetView(entry: $0) }
            .configurationDisplayName("12 недель")
            .description("Ход цикла и быстрый переход к голосовым итогам.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
