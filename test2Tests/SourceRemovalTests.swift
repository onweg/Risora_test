import Testing
import Foundation
@testable import Risora

struct SourceRemovalTests {
    let day = CycleCalendar.date(2026, 12, 25)

    @Test func removingAllDefaultsSurvivesRelaunch() throws {
        var log = UsageLog()
        log.prepareWebsites()
        let site = try #require(log.sources.first(where: { $0.website }))
        let app = log.sources[0]
        try log.setTotal(3600, for: app.id, on: day, now: day)
        log.sources[1].archived = true
        for source in log.sources { log.removeSource(source.id, now: day) }
        var copy = try JSONDecoder().decode(UsageLog.self, from: JSONEncoder().encode(log))
        copy.prepareWebsites()
        #expect(copy.sources.isEmpty)
        #expect(SafariTracking(log: copy).sourceID == nil)
        #expect(!copy.needsWebsiteSetup)
        #expect(copy.ranking(from: day, to: CycleCalendar.adding(1, to: day)).first?.seconds == 3600)
        copy.event(app.id, opening: true, now: day)
        copy.event(site.id, opening: true, now: day)
        #expect(copy.sources.isEmpty)
        let newID = copy.addSource(name: "YouTube", website: false)
        #expect(newID != app.id)
        #expect(copy.record(newID, on: day)?.seconds == 3600)
        try copy.validate()
    }

    @Test func removingAppDoesNotRemoveSite() throws {
        var log = UsageLog()
        log.prepareWebsites()
        let site = try #require(log.sources.first(where: { $0.website }))
        log.removeSource(log.sources[0].id)
        #expect(SafariTracking(log: log).sourceID == site.id)
        #expect(log.sources.count == 2)
        try log.validate()
    }

    @Test func deletedWebsiteKeepsItsHistoryAndDoesNotTrackOtherSites() throws {
        var log = UsageLog()
        log.prepareWebsites()
        let site = try #require(log.sources.first(where: { $0.website }))
        let other = log.addSource(name: "example.com", website: true)
        log.days.append(UsageDay(sourceID: site.id, day: day, measured: 90))
        log.removeSource(site.id, now: day.addingTimeInterval(90))
        log.removeSource(site.id, now: day.addingTimeInterval(125))
        #expect(SafariTracking(log: log).sourceID == nil)
        #expect(log.sources.contains { $0.id == other })
        #expect(log.record(site.id, on: day)?.seconds == 90)
        let restored = log.addSource(name: "m.youtube.com", website: true)
        #expect(SafariTracking(log: log).sourceID == restored)
        #expect(log.record(restored, on: day)?.seconds == 90)
        try log.validate()
    }
}
