import Foundation
import CoreData
import Testing
@testable import Risora

struct CycleTests {
    func temporaryStore() throws -> CycleStore {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return CycleStore(directory: url)
    }
    @Test func fixedCycleBoundaries() {
        let cycle = CycleState().currentCycle
        #expect(cycle.start == CycleCalendar.date(2026, 11, 9))
        #expect(cycle.end == CycleCalendar.date(2027, 2, 1))
        #expect(cycle.weekNumber(on: CycleCalendar.date(2026, 11, 15)) == 1)
        #expect(cycle.weekNumber(on: CycleCalendar.date(2026, 11, 16)) == 2)
        #expect(cycle.weekNumber(on: CycleCalendar.date(2027, 1, 31)) == 12)
        #expect(cycle.contains(CycleCalendar.date(2027, 1, 31)))
        #expect(!cycle.contains(cycle.end))
        #expect(cycle.elapsed(on: cycle.end) == 1)
    }
    @Test func moneyParsesExactlyWithoutFloatingPoint() {
        #expect(MoneyAmount.parse("12,34") == 1234)
        #expect(MoneyAmount.parse("0.10") == 10)
        #expect(MoneyAmount.parse("10.1") == 1010)
        #expect(MoneyAmount.parse("10.001") == nil)
        #expect(MoneyAmount.parse("-20") == nil)
        #expect(MoneyAmount.parse("1e5") == nil)
        #expect(MoneyAmount.parse("0") == nil)
        #expect(MoneyAmount.parse("999999999999999999999") == nil)
    }
    @Test func unknownIsDifferentFromZero() throws {
        var state = CycleState()
        let action = CycleAction(name: "Тренировка", targets: [.init(from: .distantPast, count: 3)])
        state.actions = [action]
        #expect(state.count(action.id, on: Date()) == nil)
        try state.setCount(0, for: action.id, on: Date())
        #expect(state.count(action.id, on: Date()) == 0)
        try state.setCount(nil, for: action.id, on: Date())
        #expect(state.count(action.id, on: Date()) == nil)
    }
    @Test func pinLimitDoesNotCommitPartialChanges() throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let actions = (1...4).map { CycleAction(name: "Действие \($0)", targets: [.init(from: .distantPast, count: 1)]) }
        try store.update { state in
            state.actions = actions
            for action in actions.prefix(3) { try state.pin(action.id, enabled: true) }
        }
        #expect(throws: CycleError.self) { try store.update { try $0.pin(actions[3].id, enabled: true) } }
        #expect(try store.read().pinnedIDs == Array(actions.prefix(3)).map(\.id))
    }
    @Test func editsDoNotRewriteOldTargets() {
        let action = CycleAction(name: "Зал", targets: [
            .init(from: CycleCalendar.date(2026, 11, 9), count: 3),
            .init(from: CycleCalendar.date(2026, 11, 16), count: 2)
        ])
        #expect(action.target(on: CycleCalendar.date(2026, 11, 9)) == 3)
        #expect(action.target(on: CycleCalendar.date(2026, 11, 16)) == 2)
    }
    @Test func independentStoreInstancesPreserveEachOthersChanges() throws {
        let first = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: first.directory) }
        let second = CycleStore(directory: first.directory)
        let action = CycleAction(name: "Шаг", targets: [.init(from: .distantPast, count: 1)])
        try first.update { $0.actions = [action] }
        DispatchQueue.concurrentPerform(iterations: 20) { index in
            let store = index % 2 == 0 ? first : second
            do { try store.update { state in try state.setCount((state.count(action.id, on: Date()) ?? 0) + 1, for: action.id, on: Date()) } }
            catch { Issue.record(error) }
        }
        #expect(try first.read().count(action.id, on: Date()) == 20)
    }
    @Test func corruptFileIsNotSilentlyReset() throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let corrupt = Data("not json".utf8)
        try corrupt.write(to: store.stateURL)
        #expect(throws: (any Error).self) { try store.update { $0.legacyImported = true } }
        #expect(try Data(contentsOf: store.stateURL) == corrupt)
    }
    @Test func backupRoundTripIncludesAudioAndPreservesPreviousFiles() throws {
        let store = try temporaryStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let name = UUID().uuidString + ".m4a"
        let audio = Data([1, 2, 3])
        try audio.write(to: store.audioURL(name))
        let review = WeeklyReview(week: CycleCalendar.week(Date()), text: "Итоги", audioFile: name)
        try store.update { $0.reviews = [review] }
        let backup = try store.exportArchive()
        try store.update { $0.reviews = [] }
        try store.restore(backup)
        let loaded = try store.read()
        #expect(loaded.reviews.first?.text == "Итоги")
        let newName = try #require(loaded.reviews.first?.audioFile)
        #expect(newName != name)
        #expect(try Data(contentsOf: store.audioURL(newName)) == audio)
        #expect(try Data(contentsOf: store.audioURL(name)) == audio)
    }
    @Test func unsafeAudioPathsAreRejected() throws {
        var state = CycleState()
        state.reviews = [WeeklyReview(week: Date(), audioFile: "../../test.m4a")]
        #expect(throws: CycleError.self) { try state.validate() }
    }
    @Test @MainActor func legacyImportIsIdempotentAndDoesNotConvertBadHabitsToAchievements() throws {
        let persistence = PersistenceController(inMemory: true)
        let context = persistence.container.viewContext
        let habit = Habit(context: context)
        habit.id = UUID(); habit.name = "Старая привычка"; habit.type = "bad"; habit.weeklyTarget = 3
        habit.createdAt = CycleCalendar.date(2026, 11, 9)
        let completion = HabitCompletion(context: context)
        completion.habit = habit; completion.date = CycleCalendar.date(2026, 11, 10)
        var state = CycleState()
        CycleViewModel.importLegacy(habits: [habit], completions: [completion], into: &state)
        CycleViewModel.importLegacy(habits: [habit], completions: [completion], into: &state)
        #expect(state.actions.count == 1)
        #expect(state.actions[0].archived)
        #expect(state.actions[0].legacyNegative)
        #expect(state.days[0].count == 1)
        #expect(habit.name == "Старая привычка")
    }
}
