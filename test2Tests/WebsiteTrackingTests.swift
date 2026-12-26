import Testing
import Foundation
@testable import Risora

struct WebsiteTrackingTests {
    let day = CycleCalendar.date(2026, 12, 25)

    @Test func siteIsSeparateFromYouTubeAppAndSurvivesReload() throws {
        var log = UsageLog()
        let apps = log.sources
        try log.setTotal(60, for: apps[0].id, on: day, now: day)
        log.prepareWebsites()
        let site = try #require(log.sources.first(where: { $0.website }))
        #expect(site.website && site.name == "youtube.com")
        var reloaded = try JSONDecoder().decode(UsageLog.self, from: JSONEncoder().encode(log))
        reloaded.prepareWebsites()
        #expect(reloaded.sources == apps + [site])
        #expect(reloaded.record(apps[0].id, on: day)?.seconds == 60)
        #expect(reloaded.record(site.id, on: day) == nil)
        reloaded.sources[2].archived = true
        reloaded.prepareWebsites()
        #expect(SafariTracking(log: reloaded).sourceID == nil)
    }

    @Test func migratingOldTimerDoesNotAddTimeOrStopAppTracking() throws {
        var log = UsageLog()
        let appID = log.sources[0].id
        log.event(appID, opening: true, now: day)
        let site = UsageSource(name: "https://m.youtube.com/watch?v=123", website: true, started: day)
        log.sources.append(site)
        log.days.append(UsageDay(sourceID: site.id, day: day, measured: 90))
        let encoded = try JSONEncoder().encode(log)
        var old = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        old["timerSiteID"] = site.id.uuidString
        old["timerRevision"] = UUID().uuidString
        var restored = try JSONDecoder().decode(UsageLog.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(restored.needsWebsiteSetup)
        restored.prepareWebsites()
        #expect(!restored.needsWebsiteSetup)
        #expect(restored.sources.count == 3)
        #expect(SafariTracking(log: restored).sourceID == site.id)
        restored.event(site.id, opening: true, now: day + 10)
        #expect(restored.sources.last?.started == nil)
        #expect(restored.sources.first?.started == day)
        #expect(restored.record(site.id, on: day)?.seconds == 90)
        try restored.validate()
    }

    @Test func importsSiteAliasesButNeverEntireBrowserOrApp() {
        var log = UsageLog()
        log.prepareWebsites()
        func rows(_ text: String) -> [ScreenImport.Row] {
            ScreenImport.match([.init(text: text, box: .zero)], sources: log.sources)
        }
        for host in ["www.youtube.com", "youtube.com", "m.youtube.com"] {
            #expect(rows(host + " 15 мин").first?.id == SafariTracking(log: log).sourceID)
        }
        #expect(rows("YouTube 15 мин").first?.id == log.sources[0].id)
        for label in ["Safari", "Яндекс Браузер", "youtube.com.example.org", "notyoutube.com"] {
            #expect(rows(label + " 1 ч").isEmpty)
        }
    }
}
