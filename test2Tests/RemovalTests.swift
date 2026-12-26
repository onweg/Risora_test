import Testing
import Foundation
@testable import Risora

struct RemovalTests {
    let monday = CycleCalendar.date(2026, 12, 28)
    let id = UUID()

    @Test func removesPlannedActionAndKeepsClosedDays() throws {
        let tuesday = CycleCalendar.adding(1, to: monday)
        let next = CycleCalendar.adding(7, to: monday)
        var state = CycleState()
        state.legacyImported = true
        state.actions = [CycleAction(id: id, name: "Чтение", targets: [monday,next].map {
            WeeklyTarget(from: $0, count: 4, daily: [1,2,0,1,0,0,0])
        })]
        state.planWeeks = [monday,next].map { PlanWeek(start: $0, focus: "Тема", actionIDs: [id], voiceActionID: id) }
        state.preferences.moneyActionID = id
        try state.pin(id, enabled: true)
        state.calendarPlan = CalendarPlan()
        state.calendarPlan?.connect(actionID: id, event: CalendarEventReference(calendarID: "test", itemID: "x", externalID: nil, originalOccurrence: nil), wholeSeries: false, title: "Занятие")
        try state.setCount(1, for: id, on: tuesday, now: tuesday)
        state.reviews = [WeeklyReview(week: monday, text: "Запись", session: SessionReference(actionID: id, name: "Чтение", day: tuesday, number: 1))]
        state.removeAction(id, now: tuesday)
        try state.validate()
        #expect(state.pinnedIDs.isEmpty)
        #expect(state.calendarPlan?.links.isEmpty == true)
        #expect(state.preferences.moneyActionID == nil)
        #expect(state.todayChecklist(on: tuesday).isEmpty)
        #expect(state.plan(on: next)?.actionIDs.isEmpty == true)
        #expect(state.plan(on: next)?.focus == "Тема")
        #expect(state.plan(on: tuesday)?.voiceActionID == nil)
        let week = try #require(state.plan(on: tuesday))
        #expect(state.scores(for: week, now: next).discipline == 0.5)
        #expect(state.scores(for: week, now: next).completion == 0.5)
        #expect(!state.canLog(id, on: tuesday, now: tuesday))
        #expect(state.reviews.first?.text == "Запись")
        #expect(state.count(id, on: tuesday) == 1)
        let copy = try JSONDecoder().decode(CycleState.self, from: JSONEncoder().encode(state))
        try copy.validate()
        #expect(copy.todayChecklist(on: next).isEmpty)
    }

    @Test func negativeHabitDisappearsEvenFromInactiveList() throws {
        var state = CycleState()
        state.legacyImported = true
        state.actions = [CycleAction(id: id, name: "Случай", legacyNegative: true, targets: [.init(from: monday, count: 1)])]
        try state.changeIncident(id: id, day: monday, expected: 0, delta: 1, now: monday)
        state.removeAction(id, now: monday)
        state.prepareAttention()
        try state.changeIncident(id: id, day: monday, expected: 1, delta: 1, now: monday)
        try state.validate()
        #expect(state.count(id, on: monday) == 1)
        #expect(state.counters(on: monday).isEmpty)
    }

    @Test func removingLastUnusedItemLeavesWeekAndNoQuota() throws {
        var state = CycleState()
        state.actions = [CycleAction(id: id, name: "Проба", targets: [.init(from: monday, count: 1)])]
        state.planWeeks = [.init(start: monday, focus: "Тема", actionIDs: [id])]
        state.removeAction(id, now: monday)
        state.removeAction(id, now: monday)
        try state.validate()
        let week = try #require(state.plan(on: monday))
        #expect(week.actionIDs.isEmpty)
        #expect(state.actions.isEmpty)
        #expect(state.scores(for: week, now: monday).completion == nil)
    }

    @Test func removeDiaryAudioOnlyAndLastCopy() throws {
        let store = CycleStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let name = UUID().uuidString + ".m4a"
        let url = try store.audioURL(name)
        try Data([1,2,3]).write(to: url)
        let a = WeeklyReview(week: monday, text: "Первый", audioFile: name)
        let b = WeeklyReview(week: monday, text: "Второй", audioFile: name)
        try store.update { $0.reviews = [a,b] }
        let first = try store.removeReview(a.id, audioOnly: true)
        #expect(first.reviews[0].audioFile == nil)
        #expect(first.reviews[0].text == "Первый")
        #expect(FileManager.default.fileExists(atPath: url.path))
        _ = try store.removeReview(b.id)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try store.read().reviews.count == 1)
        let archive = try JSONDecoder().decode(CycleArchive.self, from: store.exportArchive())
        #expect(archive.audio.isEmpty)
        #expect(archive.state.reviews.first?.id == a.id)
    }
}
