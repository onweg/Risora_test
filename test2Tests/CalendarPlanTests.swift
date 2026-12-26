import Foundation
import Testing
import EventKit
@testable import Risora

struct CalendarPlanTests {
    let actionID = UUID()
    let otherActionID = UUID()
    func reference(day: Int = 9, item: String = "local-series", calendar: String = "personal") -> CalendarEventReference {
        CalendarEventReference(calendarID: calendar, itemID: item, externalID: "server-series", originalOccurrence: CycleCalendar.date(2026, 11, day))
    }
    @Test func repeatingSeriesDoesNotNeedLinkingEveryWeek() {
        var plan = CalendarPlan()
        plan.connect(actionID: actionID, event: reference(), wholeSeries: true, title: "Зал")
        #expect(plan.link(for: reference(day: 16))?.actionID == actionID)
        #expect(plan.link(for: reference(day: 23))?.actionID == actionID)
    }
    @Test func individualOccurrenceDoesNotMatchNextWeek() {
        var plan = CalendarPlan()
        plan.connect(actionID: actionID, event: reference(), wholeSeries: false, title: "Зал")
        #expect(plan.link(for: reference())?.actionID == actionID)
        #expect(plan.link(for: reference(day: 16)) == nil)
    }
    @Test func individualOccurrenceCanOverrideSeriesWithoutDuplicatingPlan() {
        var plan = CalendarPlan()
        plan.connect(actionID: actionID, event: reference(), wholeSeries: true, title: "Учёба")
        plan.connect(actionID: otherActionID, event: reference(day: 16), wholeSeries: false, title: "Практика")
        #expect(plan.link(for: reference(day: 16))?.actionID == otherActionID)
        #expect(plan.link(for: reference(day: 23))?.actionID == actionID)
        plan.connect(actionID: actionID, event: reference(day: 16), wholeSeries: false, title: "Учёба")
        #expect(plan.links.count == 2)
    }
    @Test func serverIDSurvivesLocalIDRefreshButDoesNotMatchCopyInAnotherCalendar() {
        var plan = CalendarPlan()
        plan.connect(actionID: actionID, event: reference(), wholeSeries: true, title: "Зал")
        #expect(plan.link(for: reference(day: 16, item: "new-local-id"))?.actionID == actionID)
        #expect(plan.link(for: reference(day: 16, item: "copy-id", calendar: "shared-copy")) == nil)
    }
    @Test func movingSingleEventDoesNotNeedItsPreviousStartTime() {
        var event = reference()
        event.originalOccurrence = nil
        var plan = CalendarPlan()
        plan.connect(actionID: actionID, event: event, wholeSeries: true, title: "Занятие")
        #expect(plan.links[0].wholeSeries == false)
        #expect(plan.link(for: event)?.actionID == actionID)
    }
    @Test func legacyBackupWithoutCalendarFieldsStillDecodes() throws {
        var old = CycleState()
        old.version = 1
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        json.removeValue(forKey: "calendarPlan")
        let loaded = try JSONDecoder().decode(CycleState.self, from: JSONSerialization.data(withJSONObject: json))
        try loaded.validate()
        #expect(loaded.calendarPlan == nil)
        #expect(loaded.cycles == old.cycles)
    }
    @Test func linkingDoesNotMarkAnythingAsCompleted() throws {
        var state = CycleState()
        state.actions = [CycleAction(id: actionID, name: "Зал", targets: [.init(from: .distantPast, count: 3)])]
        state.calendarPlan = CalendarPlan()
        state.calendarPlan?.connect(actionID: actionID, event: reference(), wholeSeries: true, title: "Тренировка")
        try state.validate()
        #expect(state.count(actionID, on: CycleCalendar.date(2026, 11, 9)) == nil)
        #expect(state.days.isEmpty)
    }
    @Test func calendarLinksSurviveBackupAndRestore() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = CycleStore(directory: directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        try store.update { state in
            state.actions = [CycleAction(id: actionID, name: "Зал", targets: [.init(from: .distantPast, count: 3)])]
            state.calendarPlan = CalendarPlan(selectedCalendarIDs: ["personal"])
            state.calendarPlan?.connect(actionID: actionID, event: reference(), wholeSeries: true, title: "Тренировка")
        }
        let archive = try store.exportArchive()
        try store.update { $0.calendarPlan = nil }
        try store.restore(archive)
        let state = try store.read()
        #expect(state.version == 2)
        #expect(state.calendarPlan?.link(for: reference(day: 16))?.actionID == actionID)
        #expect(state.calendarPlan?.selectedCalendarIDs == ["personal"])
    }
    @Test func changedIdentityNeedsConfirmationInsteadOfTitleBasedAutoLinking() {
        var plan = CalendarPlan()
        plan.connect(actionID: actionID, event: reference(), wholeSeries: true, title: "Зал")
        var changed = reference(day: 16, item: "new-exception")
        changed.externalID = "new-external-id"
        changed.isDetached = true
        #expect(plan.link(for: changed) == nil)
        #expect(plan.suggestedActionID(for: changed, title: "Зал") == actionID)
        #expect(plan.links.count == 1)
    }
    @Test func ambiguousTitlesAreNeverPreselected() {
        var plan = CalendarPlan()
        plan.connect(actionID: actionID, event: reference(), wholeSeries: true, title: "Учёба")
        var unrelated = reference(item: "unrelated-series")
        unrelated.externalID = "unrelated-external"
        plan.connect(actionID: otherActionID, event: unrelated, wholeSeries: true, title: "Учёба")
        var moved = reference(item: "moved")
        moved.externalID = "moved-external"
        #expect(plan.suggestedActionID(for: moved, title: "Учёба") == nil)
    }
    @Test func confirmedExceptionSurvivesItsNextMove() {
        var original = reference(item: "exception")
        original.isDetached = true
        var moved = original
        moved.originalOccurrence = CycleCalendar.date(2026, 11, 10)
        var plan = CalendarPlan()
        plan.connect(actionID: actionID, event: original, wholeSeries: false, title: "Зал")
        #expect(plan.link(for: moved)?.actionID == actionID)
    }

    @Test func firstCalendarUpdateKeepsOriginalV1File() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = CycleStore(directory: directory)
        var old = CycleState(); old.version = 1
        let original = try JSONEncoder().encode(old)
        try original.write(to: store.stateURL)
        try store.update { $0.calendarPlan = CalendarPlan() }
        #expect(try store.read().version == 2)
        #expect(try Data(contentsOf: directory.appendingPathComponent("state-before-calendar-v2.json")) == original)
    }

}
