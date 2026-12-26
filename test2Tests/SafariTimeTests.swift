import Foundation
import Testing
@testable import Risora

struct SafariTimeTests {
    let day = CycleCalendar.date(2026, 12, 25)

    @Test func importsDeltasAndDoesNotRestoreDeletedDay() throws {
        var log = UsageLog()
        log.prepareWebsites()
        let config = SafariTracking(log: log)
        let id = try #require(config.sourceID)
        var snapshot = SafariTotals(sourceID: id)
        let saved13 = snapshot.record(from: day, to: day + 15, tracking: config, now: day + 16)
        #expect(saved13)
        let saved14 = snapshot.record(from: day, to: day + 15, tracking: config, now: day + 17)
        #expect(!saved14)
        log.importSafari(snapshot)
        log.importSafari(snapshot)
        #expect(log.record(id, on: day)?.seconds == 15)
        log = try JSONDecoder().decode(UsageLog.self, from: JSONEncoder().encode(log))
        let saved19 = snapshot.record(from: day + 10, to: day + 25, tracking: config, now: day + 25)
        #expect(saved19)
        log.importSafari(snapshot)
        #expect(log.record(id, on: day)?.seconds == 25)
        log.days.removeAll()
        let saved23 = snapshot.record(from: day + 25, to: day + 30, tracking: config, now: day + 31)
        #expect(saved23)
        log.importSafari(snapshot)
        #expect(log.record(id, on: day)?.seconds == 5)
        try log.validate()
    }

    @Test func countsVisibleTimeUntilWebsiteRemoved() throws {
        var log = UsageLog()
        log.prepareWebsites()
        let id = try #require(SafariTracking(log: log).sourceID)
        var snapshot = SafariTotals(sourceID: id)
        let saved35 = snapshot.record(from: day, to: day + 15, tracking: SafariTracking(log: log), now: day + 15)
        #expect(saved35)
        let tracking = SafariTracking(log: log)
        let saved38 = snapshot.record(from: day + 15, to: day + 30, tracking: tracking, now: day + 30)
        #expect(saved38)
        let saved39 = snapshot.record(from: day + 30, to: day + 100, tracking: tracking, now: day + 101)
        #expect(!saved39)
        log.importSafari(snapshot)
        #expect(log.record(id, on: day)?.seconds == 30)
        log.removeSource(id, now: day + 100)
        #expect(SafariTracking(log: log).sourceID == nil)
        let saved44 = snapshot.record(from: day + 100, to: day + 115, tracking: SafariTracking(log: log), now: day + 115)
        #expect(!saved44)
    }

    @Test func splitsAtMoscowMidnightAndKeepsManualTotal() throws {
        var log = UsageLog()
        log.prepareWebsites()
        let id = try #require(SafariTracking(log: log).sourceID)
        var snapshot = SafariTotals(sourceID: id)
        let saved52 = snapshot.record(from: day - 7, to: day + 8, tracking: SafariTracking(log: log), now: day + 9)
        #expect(saved52)
        let copy = try JSONDecoder().decode(SafariTotals.self, from: JSONEncoder().encode(snapshot))
        try log.setTotal(60, for: id, on: day, now: day + 8)
        log.importSafari(copy)
        #expect(log.record(id, on: day - 10)?.seconds == 7)
        #expect(log.record(id, on: day)?.measured == 8)
        #expect(log.record(id, on: day)?.seconds == 60)
    }
}
