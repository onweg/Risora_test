import Foundation
import Testing
@testable import Risora

struct TodayChecklistTests {
    private let day = CycleCalendar.date(2026, 12, 28)
    private func sample(_ n: Int) -> CycleState {
        var state = CycleState()
        state.legacyImported = true
        state.actions = (0..<n).map { CycleAction(name: "Дело \($0)", targets: [.init(from: day, count: 3)]) }
        return state
    }

    @Test func priorityOnlyShowsAvailableActionsOnce() {
        var state = sample(8)
        let ids = state.actions.map(\.id)
        state.pinnedIDs = [ids[5], ids[4], ids[2]]
        state.actions[0].archived = true
        state.actions[1].targets[0].daily = [1,1,1,0,0,0,0]
        state.actions[2].targets[0].daily = [1,1,1,0,0,0,0]
        state.actions[3].targets[0].from = CycleCalendar.adding(7, to: day)
        state.actions[4].targets[0].daily = [0,1,1,1,0,0,0]
        state.actions[7].targets[0].daily = [0,1,1,1,0,0,0]
        let list = state.todayChecklist(on: day)
        #expect(list.map(\.id) == [ids[2], ids[1], ids[5], ids[6], ids[4]])
    }

    @Test func paginationAndClamping() {
        let list = sample(8).todayChecklist(on: day)
        for size in [3, 7] {
            let last = TodayPage(items: list, size: size, requested: 900)
            #expect(last.index == last.total - 1)
            #expect(last.total == (size == 3 ? 3 : 2))
            let all = (0..<last.total).flatMap { TodayPage(items: list, size: size, requested: $0).items }
            #expect(all.map(\.id) == list.map(\.id))
        }
        #expect(TodayPage(items: [], size: 3, requested: 7).items.isEmpty)
    }

    @Test func newDayResetsPageSizesIndependently() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        TodayPage.save(2, to: defaults, day: day, size: 3)
        #expect(TodayPage.read(from: defaults, day: day.addingTimeInterval(400), size: 3) == 2)
        #expect(TodayPage.read(from: defaults, day: day, size: 7) == 0)
        #expect(TodayPage.read(from: defaults, day: CycleCalendar.adding(1, to: day), size: 3) == 0)
    }

    @Test func repeatTapsAndUndoPreserveTheRest() throws {
        var state = sample(4)
        let id = state.actions[3].id
        state.actions[3].targets[0] = .init(from: day, count: 14, daily: Array(repeating: 2, count: 7))
        let order = state.todayChecklist(on: day).map(\.id)
        for (old, new) in [(0,1), (0,1), (1,0), (0,1), (1,2), (2,1), (1,0)] {
            try state.markFromWidget(id: id, day: day, expected: old, desired: new, now: day)
            #expect((state.count(id, on: day) ?? 0) == new)
            let items = state.todayChecklist(on: day)
            #expect(items.map(\.id) == order)
            #expect(items.first?.done == (new == 2))
        }
        #expect(state.days.isEmpty)
    }

    @Test func concurrentAndStaleWidgetEdits() throws {
        let store = CycleStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let state = sample(2)
        let id = state.actions[0].id
        try store.update { $0 = state }
        try store.update { try $0.markFromWidget(id: id, day: day, expected: 0, desired: 1, now: day) }
        let app = CycleStore(directory: store.directory)
        #expect(try app.read().count(id, on: day) == 1)
        try app.update { try $0.setCount(2, for: id, on: day, now: day) }
        try store.update { try $0.markFromWidget(id: id, day: day, expected: 1, desired: 0, now: day) }
        try store.update { try $0.markFromWidget(id: id, day: day, expected: 2, desired: 1, now: CycleCalendar.adding(1, to: day)) }
        #expect(try app.read().count(id, on: day) == 2)
        try app.update { $0.actions[0].archived = true }
        try store.update { try $0.markFromWidget(id: id, day: day, expected: 2, desired: 1, now: day) }
        #expect(try app.read().count(id, on: day) == 2)
    }

    @Test func flexibleGoalStaysUntilMidnight() throws {
        var state = sample(1)
        state.actions[0].targets[0].count = 1
        let id = state.actions[0].id
        try state.markFromWidget(id: id, day: day, expected: 0, desired: 1, now: day)
        #expect(state.todayChecklist(on: day).first?.done == true)
        #expect(state.todayChecklist(on: CycleCalendar.adding(1, to: day)).isEmpty)
        #expect(state.todayChecklist(on: CycleCalendar.adding(7, to: day)).first?.done == false)
    }
}
