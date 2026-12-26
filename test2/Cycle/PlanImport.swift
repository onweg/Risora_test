#if DEBUG
import Foundation

// Apply a personal schedule supplied at launch to the latest database transaction.
// A repeated launch cannot replace edits or reset completed days.
struct PlanImport: Decodable {
    let cycleID: UUID
    let start: Date
    let archive: [UUID]
    let pins: [UUID]
    let goals: [String]
    let rows: [Row]
    let voiceID: UUID
    struct Row: Decodable {
        let id: UUID
        let name: String
        let count: Int
        let daily: [Int]?
        let detail: String
    }

    func apply(to state: inout CycleState) throws {
        guard state.currentCycle.id == cycleID, !goals.isEmpty,
              state.plan(on: start) == nil, !rows.isEmpty,
              Set(archive).isDisjoint(with: rows.map(\.id)) else { throw PlanError.conflict }
        for i in state.actions.indices where archive.contains(state.actions[i].id) {
            state.actions[i].archived = true
        }
        if let id = state.preferences.moneyActionID, archive.contains(id) { state.preferences.moneyActionID = nil }
        let weeks = goals.enumerated().map { index, goal in
            PlanWeek(start: CycleCalendar.adding(7 * index, to: start), focus: goal,
                     actionIDs: rows.map(\.id), voiceActionID: voiceID)
        }
        for row in rows {
            let rules = weeks.map { WeeklyTarget(from: $0.start, count: row.count, daily: row.daily, detail: row.detail) }
            if let index = state.actions.firstIndex(where: { $0.id == row.id }) {
                guard !state.actions[index].targets.contains(where: { $0.from >= start }) else { throw PlanError.conflict }
                state.actions[index].targets += rules
                state.actions[index].archived = false
            } else {
                state.actions.append(CycleAction(id: row.id, name: row.name, createdAt: start, targets: rules))
            }
        }
        state.planWeeks = (state.planWeeks ?? []) + weeks
        state.pinnedIDs = pins
        try state.validate()
    }
}
#endif
