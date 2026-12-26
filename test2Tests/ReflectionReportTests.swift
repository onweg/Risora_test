import Foundation
import Testing
@testable import Risora

struct ReflectionReportTests {
    let monday = CycleCalendar.date(2026, 12, 28)
    let id = UUID()
    func note(_ text: String, week: Date? = nil, number: Int = 1) -> WeeklyReview {
        let start = week ?? monday
        return WeeklyReview(week: start, createdAt: start, text: text, isDraft: false,
                            session: SessionReference(actionID: id, name: "C++", day: start, number: number))
    }
    func makeReport(_ notes: [WeeklyReview]) -> ReflectionReport {
        var state = CycleState()
        state.reviews = notes
        return ReflectionReport(state: state, start: monday, end: CycleCalendar.adding(7, to: monday),
                                now: CycleCalendar.adding(9, to: monday))
    }

    @Test func separatesUnderstandingFromQuestionsAndIntent() {
        let item = note("Сегодня написал очередь. Я понял mutex, но пока не понял condition_variable. Завтра хочу проверить остановку.")
        let result = makeReport([item])
        #expect(result.groups[.progress]?.count == 1)
        #expect(result.groups[.learned]?.first?.text.contains("mutex") == true)
        #expect(result.groups[.question]?.first?.text.contains("condition_variable") == true)
        #expect(result.nextStep?.contains("остановку") == true)
        #expect(result.groups[.question]?.first?.source.id == item.id)
    }

    @Test func handlesSpeechWithoutPunctuation() {
        let result = makeReport([note("разобрался с потоками пока не понимаю мьютекс завтра попробую ещё раз")])
        #expect(result.groups[.learned]?.count == 1)
        #expect(result.groups[.question]?.count == 1)
        #expect(result.groups[.next]?.count == 1)
    }

    @Test func doesNotMislabelFailedOrPlannedWorkAsDone() {
        let report = makeReport([note("Не удалось запустить код. Не решил задачу. Хочу научиться писать тесты.")])
        #expect(report.groups[.progress] == nil)
        #expect(report.groups[.learned] == nil)
        #expect(report.groups[.question]?.count == 2)
    }

    @Test func weeklyBoundaryDraftsAndUntranscribedAudio() {
        var audio = note("")
        audio.audioFile = UUID().uuidString + ".m4a"
        var draft = note("Черновик")
        draft.isDraft = true
        let weekly = WeeklyReview(week: monday, text: "Разобрался с потоками", isDraft: false)
        let result = makeReport([audio, draft, weekly, note("Раньше", week: CycleCalendar.adding(-7, to: monday)),
                                 note("Позже", week: CycleCalendar.adding(7, to: monday))])
        #expect(result.notes.count == 2)
        #expect(result.missingText.map(\.id) == [audio.id])
        #expect(!result.summary.contains("Черновик"))
        #expect(result.groups[.learned]?.count == 1)
    }

    @Test func resolvedQuestionsStayScopedToTheirSource() throws {
        var first = note("Как закрыть очередь?")
        let second = note("Как закрыть очередь?", number: 2)
        first.resolvedQuestions = [try #require(ReflectionExtractor.points(first).first?.key)]
        let result = makeReport([first, second])
        #expect(result.groups[.resolved]?.first?.source.id == first.id)
        #expect(result.groups[.question]?.first?.source.id == second.id)
    }

    @Test func audioCommentsNeverCompleteWeeklyReview() {
        var item = note("Проверил тесты")
        item.audioFile = UUID().uuidString + ".m4a"
        #expect(!item.earnsWeeklyCredit(wasDraft: true, now: monday))
        item.session = nil
        #expect(item.earnsWeeklyCredit(wasDraft: true, now: monday))
        #expect(!item.earnsWeeklyCredit(wasDraft: false, now: monday))
    }

    @Test func backupKeepsTwoSessionsAndOriginalAudio() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = CycleStore(directory: directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        var first = note("Понял шаблоны")
        first.audioFile = UUID().uuidString + ".m4a"
        let bytes = Data([4, 8, 15, 16, 23, 42])
        try bytes.write(to: store.audioURL(try #require(first.audioFile)))
        try store.update {
            $0.actions = [CycleAction(id: id, name: "C++", targets: [.init(from: monday, count: 3)])]
            $0.reviews = [first, note("Что такое RAII?", number: 2)]
        }
        let archive = try store.exportArchive()
        try store.restore(archive)
        let state = try store.read()
        #expect(state.reviews.compactMap { $0.session?.number } == [1, 2])
        #expect(try Data(contentsOf: store.audioURL(try #require(state.reviews[0].audioFile))) == bytes)
        #expect(state.days.isEmpty)
    }

    @Test func cycleUsesAllWeeksAndExcludesNextCycle() {
        var state = CycleState()
        let cycle = state.currentCycle
        state.reviews = (0...12).map { note("Понял тему \($0)", week: CycleCalendar.adding(7 * $0, to: cycle.start)) }
        let report = ReflectionReport(state: state, start: cycle.start, end: cycle.end, now: cycle.end)
        #expect(report.notes.count == 12)
        #expect(report.groups[.learned]?.count == 12)
        #expect(!report.summary.contains("тему 12"))
    }
}
