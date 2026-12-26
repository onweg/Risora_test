import Foundation
import Testing
@testable import Risora

struct WeekPlanTests {
    let monday = CycleCalendar.date(2026, 12, 28)
    let id = UUID()
    let second = UUID()
    var rule: WeeklyTarget { WeeklyTarget(from: monday, count: 2, daily: [1,0,1,0,0,0,0]) }
    var week: PlanWeek { PlanWeek(start: monday, focus: "Учёба", actionIDs: [id, second]) }
    var sample: CycleState {
        var state = CycleState()
        state.planWeeks = [week]
        state.actions = [CycleAction(id: id, name: "Учёба", targets: [rule]),
                         CycleAction(id: second, name: "Книга", targets: [.init(from: monday, count: 1)])]
        return state
    }

    @Test func noPenaltyBeforeMidnightOrBeforeStart() {
        let state = sample
        #expect(state.scores(for: week, now: monday).discipline == nil)
        #expect(state.scores(for: week, now: monday.addingTimeInterval(-1)).completion == nil)
        #expect(state.scores(for: week, now: monday.addingTimeInterval(86399)).discipline == nil)
        #expect(state.scores(for: week, now: monday.addingTimeInterval(86400)).discipline == 0)
    }
    @Test func cannotEditPreviousOrFutureDays() throws {
        var state = sample
        let now = CycleCalendar.adding(1, to: monday)
        #expect(throws: PlanError.self) { try state.setCount(1, for: id, on: monday, now: now) }
        #expect(throws: PlanError.self) { try state.setCount(nil, for: second, on: monday, now: now) }
        #expect(throws: PlanError.self) { try state.setCount(1, for: id, on: CycleCalendar.adding(2, to: monday), now: now) }
        #expect(throws: PlanError.self) { try state.saveRule(.init(from: monday, count: 1), for: id, following: false, now: now) }
    }
    @Test func makeupImprovesOnlyVolumeAndSurplusCannotOffsetAnotherGoal() throws {
        var state = sample
        let tue = CycleCalendar.adding(1, to: monday)
        let wed = CycleCalendar.adding(2, to: monday)
        try state.setCount(5, for: id, on: tue, now: tue)
        #expect(state.scores(for: week, now: tue).completion == 0.5)
        #expect(state.scores(for: week, now: tue).discipline == 0)
        try state.setCount(1, for: id, on: wed, now: wed)
        try state.setCount(1, for: second, on: wed, now: wed)
        #expect(state.scores(for: week, now: wed).discipline == 0.5)
        #expect(state.scores(for: week, now: wed).completion == 1)
    }
    @Test func twiceDailyAndFlexibleGoalsHaveEqualWeight() throws {
        var state = sample
        let wash = WeeklyTarget(from: monday, count: 14, daily: Array(repeating: 2, count: 7))
        try state.saveRule(wash, for: id, following: false, now: monday)
        try state.setCount(1, for: id, on: monday, now: monday)
        let tue = CycleCalendar.adding(1, to: monday)
        #expect(state.scores(for: week, now: tue).discipline == 0.5)
        #expect(state.scores(for: week, now: tue).completion == 1.0 / 28)
    }
    @Test func invalidPlanRollsBack() throws {
        var state = sample
        state.actions[0].targets[0].daily = [1]
        #expect(throws: PlanError.self) { try state.validate() }
    }
    @Test func personalImportPreservesHistoryAndRejectsDuplicate() throws {
        var state = CycleState()
        state.actions = [CycleAction(id: id, name: "Зал", targets: [.init(from: .distantPast, count: 3)])]
        state.days = [ActionDay(actionID: id, day: CycleCalendar.adding(-7, to: monday), count: 1)]
        let original = state.days
        let plan = PlanImport(cycleID: state.currentCycle.id, start: monday, archive: [], pins: [id],
            goals: ["A","B","C","D","E"], rows: [.init(id: id, name: "Зал", count: 2, daily: rule.daily, detail: ""),
            .init(id: second, name: "Итог", count: 1, daily: nil, detail: "")], voiceID: second)
        try plan.apply(to: &state)
        #expect(state.days == original)
        #expect(state.plan(on: CycleCalendar.date(2027, 1, 31))?.focus == "E")
        #expect(state.plan(on: CycleCalendar.date(2027, 2, 1)) == nil)
        #expect(throws: PlanError.self) { try plan.apply(to: &state) }
        let edited = WeeklyTarget(from: monday, count: 3)
        try state.saveRule(edited, for: id, following: false, now: monday)
        #expect(state.actions[0].target(on: CycleCalendar.adding(7, to: monday)) == 2)
        try state.saveRule(edited, for: id, following: true, now: monday)
        #expect(state.actions[0].target(on: CycleCalendar.adding(7, to: monday)) == 3)
    }
}
