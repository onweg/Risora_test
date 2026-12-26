import AppIntents
import WidgetKit

struct CompleteCycleActionIntent: AppIntent {
    static var title: LocalizedStringResource = "Изменить отметку"
    static var openAppWhenRun = false
    @Parameter(title: "Действие") var actionID: String
    @Parameter(title: "День") var day: Date
    @Parameter(title: "Было") var expectedCount: Int
    @Parameter(title: "Количество") var desiredCount: Int

    init() {}
    init(item: TodayItem, day: Date, undo: Bool = false) {
        actionID = item.id.uuidString
        self.day = day
        expectedCount = item.count
        desiredCount = undo ? item.count - 1 : item.nextCount
    }

    func perform() async throws -> some IntentResult {
        defer { WidgetCenter.shared.reloadTimelines(ofKind: "RisoraWidget") }
        guard let id = UUID(uuidString: actionID) else { return .result() }
        try CycleStore.shared().update { state in
            try state.markFromWidget(id: id, day: day, expected: expectedCount, desired: desiredCount)
        }
        return .result()
    }
}

struct ShowTodayPageIntent: AppIntent {
    static var title: LocalizedStringResource = "Листать дела на сегодня"
    static var openAppWhenRun = false
    @Parameter(title: "День") var day: Date
    @Parameter(title: "Страница") var page: Int
    @Parameter(title: "Размер страницы") var size: Int

    init() {}
    init(day: Date, page: Int, size: Int) {
        self.day = day
        self.page = page
        self.size = size
    }

    func perform() async throws -> some IntentResult {
        if CycleCalendar.day(day) == CycleCalendar.day(Date()), page >= 0 {
            TodayPage.save(page, to: .standard, day: day, size: size)
        }
        WidgetCenter.shared.reloadTimelines(ofKind: size < 0 ? "CounterWidget" : "RisoraWidget")
        return .result()
    }
}
