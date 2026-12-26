import Testing
import UIKit
import Foundation
@testable import Risora

struct AttentionTests {
    let day = CycleCalendar.date(2027, 1, 31)

    @Test func oldNegativeHabitsAreRecoveredOnlyOnce() throws {
        var state = CycleState()
        state.legacyImported = true
        let habit = CycleAction(name: "Личное", archived: true, legacyNegative: true,
                                targets: [.init(from: day, count: 2)])
        state.actions = [habit]
        state.days = [ActionDay(actionID: habit.id, day: day, count: 2)]
        let oldData = try JSONEncoder().encode(state)
        var recovered = try JSONDecoder().decode(CycleState.self, from: oldData)
        recovered.prepareAttention()
        #expect(!recovered.actions[0].archived)
        #expect(recovered.days == state.days)
        #expect(recovered.counters(on: day).first?.alias == "Привычка 1")
        #expect(recovered.todayChecklist(on: day).isEmpty)
        let id = habit.id
        for delta in [1,1] { try recovered.changeIncident(id: id, day: day, expected: 2, delta: delta, now: day) }
        #expect(recovered.count(id, on: day) == 3)
        try recovered.changeIncident(id: id, day: day, expected: 3, delta: -1, now: day)
        try recovered.changeIncident(id: id, day: day, expected: 2, delta: -1, now: CycleCalendar.adding(1, to: day))
        #expect(recovered.count(id, on: day) == 2)
        recovered.actions[0].archived = true
        recovered.prepareAttention()
        #expect(recovered.actions[0].archived)
        #expect(recovered.usage?.sources.count == 2)
        try recovered.validate()
    }

    @Test func appCloseSplitsAtMidnightAndIgnoresDuplicates() {
        var log = UsageLog()
        let id = log.sources[0].id
        let next = CycleCalendar.adding(1, to: day)
        log.event(id, opening: true, now: next.addingTimeInterval(-180))
        log.event(id, opening: false, now: next.addingTimeInterval(120))
        log.event(id, opening: false, now: next.addingTimeInterval(125))
        #expect(log.ranking(from: day, to: next).first?.seconds == 180)
        #expect(log.record(id, on: next)?.seconds == 120)
        #expect(log.ranking(from: day, to: CycleCalendar.adding(1, to: next)).first?.days == 2)
    }

    @Test func manualEntryReplacesDayAndCanBeReversed() throws {
        var state = CycleState()
        state.prepareAttention()
        var log = try #require(state.usage)
        let id = log.sources[0].id
        let site = UsageSource(name: "example.com", website: true)
        log.sources.append(site)
        log.event(id, opening: true, now: day)
        log.event(id, opening: false, now: day.addingTimeInterval(60))
        try log.setTotal(5400, for: site.id, on: day, now: day)
        for _ in 1...2 { try log.setTotal(600, for: id, on: day, now: day) }
        let ranks = log.ranking(from: state.currentCycle.start, to: state.currentCycle.end)
        #expect(ranks.map(\.seconds) == [5400, 600])
        try log.setTotal(nil, for: id, on: day, now: day)
        #expect(log.record(id, on: day)?.seconds == 60)
        state.usage = log
        let backup = try JSONEncoder().encode(CycleArchive(state: state, audio: [:]))
        let archive = try JSONDecoder().decode(CycleArchive.self, from: backup)
        try archive.state.validate()
        #expect(archive.state.usage == log)
    }

    @Test func skipsDisabledSitesAndUnclosedApps() {
        var log = UsageLog()
        log.sources[1].archived = true
        log.sources.append(UsageSource(name: "example.com", website: true))
        for source in log.sources {
            log.event(source.id, opening: true, now: day)
            log.event(source.id, opening: false, now: day.addingTimeInterval(50000))
        }
        #expect(log.days.isEmpty)
        #expect(log.sources.map(\.missedStop) == [true, false, false])
    }

    @Test func onlySelectedScreenshotRowsAreAccepted() {
        let sources = [UsageSource(name: "YouTube"), UsageSource(name: "VK"),
                       UsageSource(name: "example.com", website: true)]
        func block(_ text: String, _ x: CGFloat, _ y: CGFloat) -> ScreenImport.Block {
            .init(text: text, box: CGRect(x: x, y: y, width: 0.18, height: 0.025))
        }
        let values = ScreenImport.match([
            block("YouTube", 0.1, 0.9), block("1 ч 23 мин", 0.7, 0.901),
            block("VK Видео", 0.1, 0.81), block("3 ч", 0.7, 0.81),
            block("example.com 32m", 0.1, 0.7),
            block("VK", 0.1, 0.6), block("2 мин", 0.6, 0.5)
        ], sources: sources)
        #expect(values.map(\.minutes) == [83,32])
        #expect(ScreenImport.minutes("1h 2m") == 62)
        #expect(ScreenImport.minutes("45 мин") == 45)
        #expect(ScreenImport.minutes("25 ч") == nil)
        #expect(ScreenImport.minutes("1 ч 99 мин") == nil)
        #expect(ScreenImport.minutes("12:30") == nil)
    }

    @Test @MainActor func readsRenderedUsageRows() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 440, height: 320))
        let png = renderer.pngData { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 440, height: 320))
            let style: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 21), .foregroundColor: UIColor.black]
            for (index, pair) in [("YouTube", "1 ч 20 мин"), ("example.com", "25 мин"), ("Other", "2 ч")].enumerated() {
                let y = CGFloat(index * 70 + 50)
                pair.0.draw(at: CGPoint(x: 32, y: y), withAttributes: style)
                pair.1.draw(at: CGPoint(x: 299, y: y), withAttributes: style)
            }
        }
        let rows = try ScreenImport.parse(png, sources: [UsageSource(name: "YouTube"), UsageSource(name: "example.com", website: true)])
        #expect(rows.map(\.minutes) == [80, 25])
    }
}
