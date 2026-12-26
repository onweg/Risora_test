import Foundation

/// Local identity first; server identity is scoped to a calendar to avoid matching copies.
struct CalendarEventReference: Codable, Equatable {
    var calendarID: String
    var itemID: String
    var externalID: String?
    var originalOccurrence: Date?
    var isDetached: Bool? = nil

    func sameSeries(as other: Self) -> Bool {
        if !itemID.isEmpty && itemID == other.itemID { return true }
        guard calendarID == other.calendarID, let externalID, !externalID.isEmpty else { return false }
        return externalID == other.externalID
    }
    func sameOccurrence(as other: Self) -> Bool {
        // Once an exception has been explicitly linked, its own local ID identifies it
        // even on providers which report the moved start as occurrenceDate.
        if isDetached == true && other.isDetached == true && itemID == other.itemID { return true }
        return sameSeries(as: other) && originalOccurrence == other.originalOccurrence
    }
}
struct CalendarActionLink: Codable, Identifiable, Equatable {
    var id = UUID()
    var actionID: UUID
    var reference: CalendarEventReference
    var wholeSeries: Bool
    var title: String

    func matches(_ event: CalendarEventReference) -> Bool {
        wholeSeries ? reference.sameSeries(as: event) : reference.sameOccurrence(as: event)
    }
}
struct CalendarPlan: Codable, Equatable {
    var enabled = true
    // nil means all calendars; an empty selection deliberately means none.
    var selectedCalendarIDs: [String]?
    var links: [CalendarActionLink] = []

    func link(for event: CalendarEventReference) -> CalendarActionLink? {
        // A selected occurrence can override the general series rule.
        links.first { !$0.wholeSeries && $0.matches(event) } ?? links.first { $0.wholeSeries && $0.matches(event) }
    }
    func suggestedActionID(for event: CalendarEventReference, title: String) -> UUID? {
        guard link(for: event) == nil else { return nil }
        let candidates = Set(links.filter {
            $0.reference.calendarID == event.calendarID && $0.title == title
        }.map(\.actionID))
        return candidates.count == 1 ? candidates.first : nil
    }
    mutating func connect(actionID: UUID, event: CalendarEventReference, wholeSeries: Bool, title: String) {
        let wholeSeries = wholeSeries && event.originalOccurrence != nil
        if let i = links.firstIndex(where: { $0.wholeSeries == wholeSeries &&
            (wholeSeries ? $0.reference.sameSeries(as: event) : $0.reference.sameOccurrence(as: event)) }) {
            links[i].actionID = actionID
            links[i].reference = event
            links[i].title = title
        } else {
            links.append(CalendarActionLink(actionID: actionID, reference: event, wholeSeries: wholeSeries, title: title))
        }
    }
    func validate(actionIDs: Set<UUID>) throws {
        guard Set(links.map(\.id)).count == links.count,
              links.allSatisfy({ actionIDs.contains($0.actionID) && !$0.reference.itemID.isEmpty &&
                  !$0.reference.calendarID.isEmpty && (!$0.wholeSeries || $0.reference.originalOccurrence != nil) }) else {
            throw CycleError.invalidData
        }
        for (i, link) in links.enumerated() {
            guard !links.dropFirst(i + 1).contains(where: { other in
                other.wholeSeries == link.wholeSeries && (link.wholeSeries ?
                    link.reference.sameSeries(as: other.reference) : link.reference.sameOccurrence(as: other.reference))
            }) else { throw CycleError.invalidData }
        }
    }
}
