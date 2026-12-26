import Foundation
import EventKit
import Testing
@testable import Risora

#if targetEnvironment(simulator)
struct CalendarEventKitTests {
    // Run after the calendar permission UI test; touches only a disposable simulator calendar.
    @Test @MainActor func recurrenceMoveAndDeletionAgainstEventKit() async throws {
        let store = EKEventStore()
        try #require(EKEventStore.authorizationStatus(for: .event) == .fullAccess)
        let source = try #require(store.sources.first { $0.sourceType == .local })
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = "Risora integration test " + UUID().uuidString
        calendar.source = source
        try store.saveCalendar(calendar, commit: true)
        defer { try? store.removeCalendar(calendar, commit: true) }
        let cycle = CycleState().currentCycle
        let start = cycle.start.addingTimeInterval(10 * 3600)
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = "Тестовая тренировка"
        event.startDate = start
        event.endDate = start.addingTimeInterval(3600)
        event.timeZone = CycleCalendar.calendar.timeZone
        event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .daily, interval: 2, end: EKRecurrenceEnd(occurrenceCount: 3)))
        try store.save(event, span: .thisEvent, commit: true)
        let predicate = store.predicateForEvents(withStart: cycle.start, end: CycleCalendar.adding(7, to: cycle.start), calendars: [calendar])
        let occurrences = store.events(matching: predicate).sorted { $0.startDate < $1.startDate }
        #expect(occurrences.count == 3)
        let first = ScheduledActionEvent(try #require(occurrences.first))
        #expect(first.repeating)
        let actionID = UUID()
        var plan = CalendarPlan(selectedCalendarIDs: [calendar.calendarIdentifier])
        plan.connect(actionID: actionID, event: first.reference, wholeSeries: true, title: first.title)
        let planner = CalendarPlanner()
        planner.refresh(plan: plan, cycle: cycle)
        #expect(planner.plannedCount(actionID: actionID, from: cycle.start, to: cycle.end, plan: plan) == 3)
        let second = occurrences[1]
        let movedStart = second.startDate.addingTimeInterval(7200)
        second.startDate = movedStart
        second.endDate = movedStart.addingTimeInterval(3600)
        try store.save(second, span: .thisEvent, commit: true)
        planner.eventStore.reset()
        planner.refresh(plan: plan, cycle: cycle)
        let moved = try #require(planner.events.first { $0.start == movedStart })
        // Some providers replace the exception's IDs and occurrence date. The app must
        // show its new time and request confirmation rather than silently guess a link.
        if plan.link(for: moved.reference) == nil {
            let suggestion = try #require(plan.suggestedActionID(for: moved.reference, title: moved.title))
            #expect(suggestion == actionID)
            plan.connect(actionID: suggestion, event: moved.reference, wholeSeries: false, title: moved.title)
            planner.refresh(plan: plan, cycle: cycle)
        }
        #expect(plan.link(for: moved.reference)?.actionID == actionID)
        #expect(planner.plannedCount(actionID: actionID, from: cycle.start, to: cycle.end, plan: plan) == 3)
        try store.remove(second, span: .thisEvent, commit: true)
        planner.eventStore.reset()
        planner.refresh(plan: plan, cycle: cycle)
        #expect(planner.plannedCount(actionID: actionID, from: cycle.start, to: cycle.end, plan: plan) == 2)
    }
}
#endif
