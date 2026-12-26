import SwiftUI
import EventKit

struct ScheduledActionEvent: Identifiable {
    let event: EKEvent
    let reference: CalendarEventReference
    var id: String { "\(reference.calendarID)|\(reference.itemID)|\((reference.originalOccurrence ?? event.startDate).timeIntervalSince1970)" }
    var title: String { event.title?.isEmpty == false ? event.title : "Без названия" }
    var start: Date { event.startDate }
    var end: Date { event.endDate }
    var allDay: Bool { event.isAllDay }
    var repeating: Bool { reference.originalOccurrence != nil }
    var canLinkSeries: Bool { event.hasRecurrenceRules && !event.isDetached }

    init(_ event: EKEvent) {
        self.event = event
        reference = CalendarEventReference(calendarID: event.calendar.calendarIdentifier,
            itemID: event.calendarItemIdentifier, externalID: event.calendarItemExternalIdentifier,
            originalOccurrence: event.hasRecurrenceRules || event.isDetached ? event.occurrenceDate ?? event.startDate : nil,
            isDetached: event.isDetached)
    }
    func overlaps(from: Date, to: Date) -> Bool { start < to && end > from }
    var timeLabel: String {
        if allDay { return "Весь день" }
        let ending = CycleCalendar.day(start) == CycleCalendar.day(end) ? "HH:mm" : "d MMM, HH:mm"
        return "\(CycleCalendar.label(start, format: "HH:mm"))–\(CycleCalendar.label(end, format: ending))"
    }
}

@MainActor
final class CalendarPlanner: ObservableObject {
    let eventStore = EKEventStore()
    @Published private(set) var access = EKEventStore.authorizationStatus(for: .event)
    @Published private(set) var calendars: [EKCalendar] = []
    @Published private(set) var events: [ScheduledActionEvent] = []
    @Published private(set) var requesting = false
    @Published var message: String?
    private var plan: CalendarPlan?
    private var cycle = CycleState().currentCycle
    private var extraWeek: Date?
    private var observer: NSObjectProtocol?
    var connected: Bool { plan?.enabled == true && access == .fullAccess }

    init() {
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: eventStore, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.reload() }
        }
    }
    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    func refresh(plan: CalendarPlan?, cycle: TwelveWeekCycle) {
        self.plan = plan
        self.cycle = cycle
        reload()
    }
    func showWeek(_ date: Date) {
        extraWeek = CycleCalendar.week(date)
        reload()
    }
    func requestAccess() async -> Bool {
        guard !requesting else { return false }
        requesting = true
        defer { requesting = false }
        do {
            let granted = try await eventStore.requestFullAccessToEvents()
            access = EKEventStore.authorizationStatus(for: .event)
            if !granted { message = "Доступ к календарю не включён. Его можно разрешить в настройках iPhone." }
            return granted
        } catch { message = error.localizedDescription; return false }
    }
    private func reload() {
        access = EKEventStore.authorizationStatus(for: .event)
        guard connected else { events = []; calendars = []; return }
        calendars = eventStore.calendars(for: .event).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        let selected = calendars.filter { plan?.selectedCalendarIDs == nil || plan!.selectedCalendarIDs!.contains($0.calendarIdentifier) }
        guard !selected.isEmpty else { events = []; return }
        func fetch(_ start: Date, _ end: Date) -> [EKEvent] {
            eventStore.events(matching: eventStore.predicateForEvents(withStart: start, end: end, calendars: selected))
        }
        var fetched = fetch(cycle.start, cycle.end)
        let todayWeek = CycleCalendar.week(Date())
        let weekEnd = CycleCalendar.adding(7, to: todayWeek)
        if todayWeek < cycle.start || weekEnd > cycle.end { fetched += fetch(todayWeek, weekEnd) }
        if let extraWeek, extraWeek < cycle.start || CycleCalendar.adding(7, to: extraWeek) > cycle.end {
            fetched += fetch(extraWeek, CycleCalendar.adding(7, to: extraWeek))
        }
        var seen = Set<String>()
        events = fetched.filter { event in
            event.status != .canceled && !(event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false)
        }.map(ScheduledActionEvent.init).filter { seen.insert($0.id).inserted }.sorted { $0.start < $1.start }
    }
    func events(from: Date, to: Date) -> [ScheduledActionEvent] {
        events.filter { $0.overlaps(from: from, to: to) }
    }
    func plannedCount(actionID: UUID, from: Date, to: Date, plan: CalendarPlan?) -> Int {
        events.filter { $0.start >= from && $0.start < to && plan?.link(for: $0.reference)?.actionID == actionID }.count
    }
    func newEvent(title: String, on day: Date) -> EKEvent {
        let event = EKEvent(eventStore: eventStore)
        event.title = title
        event.calendar = eventStore.defaultCalendarForNewEvents
        let nine = CycleCalendar.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)!
        // A visible initial suggestion; the user reviews and saves in Apple's editor.
        event.startDate = max(nine, Date().addingTimeInterval(3600))
        event.endDate = event.startDate.addingTimeInterval(3600)
        event.timeZone = CycleCalendar.calendar.timeZone
        return event
    }
}
