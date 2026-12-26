import SwiftUI
import CoreData
import WidgetKit
import UniformTypeIdentifiers

@MainActor
final class CycleViewModel: ObservableObject {
    @Published private(set) var state = CycleState()
    @Published var error: String?
    @Published var safariUnavailable = false
    @Published private(set) var ready = false
    private(set) var store: CycleStore?
    let calendar = CalendarPlanner()
    let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
        reload()
    }
    func reload() {
        do {
            let store = try CycleStore.shared()
            self.store = store
            var loaded = try store.read()
            if !loaded.legacyImported {
                let habits = try context.fetch(Habit.fetchRequest()) as [Habit]
                let completions = try context.fetch(HabitCompletion.fetchRequest()) as [HabitCompletion]
                loaded = try store.update { state in
                    guard !state.legacyImported else { return }
                    Self.importLegacy(habits: habits, completions: completions, into: &state)
                }
            }
            #if DEBUG
            if let raw = ProcessInfo.processInfo.environment["RISORA_PLAN"], let data = Data(base64Encoded: raw) {
                let addition = try JSONDecoder().decode(PlanImport.self, from: data)
                if loaded.plan(on: addition.start) == nil {
                    loaded = try store.update { try addition.apply(to: &$0) }
                }
            }
            #endif
            if loaded.usage?.needsWebsiteSetup != false {
                loaded = try store.update { state in
                    state.prepareAttention()
                    state.usage?.prepareWebsites()
                }
            }
            do {
                try SafariExchange.configure(SafariTracking(log: loaded.usage))
                if let totals = try SafariExchange.totals(), let end = totals.through,
                   let source = loaded.usage?.sources.first(where: { $0.id == totals.sourceID && !$0.archived }),
                   end > (source.lastSafariEnd ?? .distantPast) {
                    loaded = try store.update { $0.usage?.importSafari(totals) }
                }
                safariUnavailable = false
            } catch { safariUnavailable = true }
            state = loaded
            calendar.refresh(plan: state.calendarPlan, cycle: state.currentCycle)
            ready = true
            WidgetCenter.shared.reloadAllTimelines()
        } catch { self.error = error.localizedDescription; ready = false }
    }
    static func importLegacy(habits: [Habit], completions: [HabitCompletion], into state: inout CycleState) {
        guard !state.legacyImported else { return }
        var ids: [NSManagedObjectID: UUID] = [:]
        for habit in habits.sorted(by: { $0.sortOrder < $1.sortOrder }) {
            let id = habit.id ?? UUID()
            ids[habit.objectID] = id
            guard !state.actions.contains(where: { $0.id == id }) else { continue }
            let created = habit.createdAt ?? CycleCalendar.date(2026, 1, 1)
            let daily = habit.targetType == "daily"
            let rawTarget = habit.targetValue > 0 ? Int(habit.targetValue) : Int(daily ? habit.dailyTarget : habit.weeklyTarget)
            let weekly = max(1, rawTarget) * (daily ? 7 : 1)
            state.actions.append(CycleAction(id: id,
                name: (habit.name?.isEmpty == false ? habit.name! : "Действие из истории"), createdAt: created,
                archived: habit.deletedFromDate != nil || habit.type == "bad", legacyNegative: habit.type == "bad",
                targets: [WeeklyTarget(from: CycleCalendar.week(created), count: weekly)]))
        }
        for completion in completions {
            guard let habit = completion.habit, let id = ids[habit.objectID], let date = completion.date else { continue }
            let day = CycleCalendar.day(date)
            if let index = state.days.firstIndex(where: { $0.actionID == id && $0.day == day }) {
                state.days[index].count += 1
            } else { state.days.append(ActionDay(actionID: id, day: day, count: 1)) }
        }
        state.legacyImported = true
    }
    @discardableResult
    func change(_ update: (inout CycleState) throws -> Void) -> Bool {
        guard let store, ready else { error = "Хранилище недоступно. Попробуйте открыть приложение снова."; return false }
        do {
            let oldPlan = state.calendarPlan
            let oldCycle = state.currentCycle
            let previous = SafariTracking(log: state.usage)
            state = try store.update(update)
            let current = SafariTracking(log: state.usage)
            if current != previous {
                do { try SafariExchange.configure(current); safariUnavailable = false }
                catch { safariUnavailable = true }
            }
            if oldPlan != state.calendarPlan || oldCycle != state.currentCycle {
                calendar.refresh(plan: state.calendarPlan, cycle: state.currentCycle)
            }
            WidgetCenter.shared.reloadAllTimelines()
            return true
        } catch { self.error = error.localizedDescription; return false }
    }
    func connectCalendar() async {
        if await calendar.requestAccess() {
            change { state in
                if state.calendarPlan == nil { state.calendarPlan = CalendarPlan() }
                state.calendarPlan?.enabled = true
            }
            calendar.refresh(plan: state.calendarPlan, cycle: state.currentCycle)
        }
    }
    func linkCalendarEvent(_ event: ScheduledActionEvent, to actionID: UUID, wholeSeries: Bool) -> Bool {
        change { state in
            guard state.actions.contains(where: { $0.id == actionID && !$0.archived }) else { throw CycleError.invalidData }
            if state.calendarPlan == nil { state.calendarPlan = CalendarPlan() }
            state.calendarPlan?.connect(actionID: actionID, event: event.reference, wholeSeries: wholeSeries && event.canLinkSeries, title: event.title)
        }
    }
    func increment(_ id: UUID, on date: Date) {
        change { state in try state.setCount((state.count(id, on: date) ?? 0) + 1, for: id, on: date) }
    }
    func saveAction(id: UUID?, name: String, target: Int, pinned: Bool) -> Bool {
        change { state in
            let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { throw CycleError.invalidData }
            let actionID = id ?? UUID()
            if let index = state.actions.firstIndex(where: { $0.id == actionID }) {
                guard state.actions[index].removedOn == nil else { throw PlanError.conflict }
                state.actions[index].name = clean
                let from = CycleCalendar.week(Date())
                if state.planWeeks?.contains(where: { $0.actionIDs.contains(actionID) && $0.start >= from }) != true {
                    state.actions[index].targets.removeAll { $0.from == from }
                    state.actions[index].targets.append(WeeklyTarget(from: from, count: target))
                }
            } else {
                guard id == nil else { throw PlanError.conflict }
                state.actions.append(CycleAction(id: actionID, name: clean,
                    targets: [WeeklyTarget(from: CycleCalendar.week(Date()), count: target)]))
            }
            if state.pinnedIDs.contains(actionID) != pinned { try state.pin(actionID, enabled: pinned) }
        }
    }
    func newReview(week: Date) -> UUID? {
        let review = WeeklyReview(week: CycleCalendar.week(week))
        return change { $0.reviews.append(review) } ? review.id : nil
    }
    func newComment(action: CycleAction, date: Date, number: Int) -> UUID? {
        let session = SessionReference(actionID: action.id, name: action.name, day: CycleCalendar.day(date), number: number)
        let note = WeeklyReview(week: CycleCalendar.week(date), session: session)
        return change { state in
            guard number > 0, number <= (state.count(action.id, on: date) ?? 0),
                  session.day <= CycleCalendar.day(Date()) else { throw PlanError.conflict }
            state.reviews.append(note)
        } ? note.id : nil
    }
    func discardEmptyReview(_ id: UUID) {
        guard state.reviews.contains(where: { $0.id == id && !$0.hasContent && $0.isDraft }) else { return }
        change { $0.reviews.removeAll { $0.id == id && !$0.hasContent && $0.isDraft } }
    }
    @discardableResult
    func updateReview(_ id: UUID, _ update: (inout WeeklyReview) -> Void) -> Bool {
        change { state in
            guard let i = state.reviews.firstIndex(where: { $0.id == id }) else { throw CycleError.invalidData }
            let wasDraft = state.reviews[i].isDraft
            update(&state.reviews[i])
            let review = state.reviews[i]
            let now = Date()
            if review.earnsWeeklyCredit(wasDraft: wasDraft, now: now),
               let id = state.plan(on: now)?.voiceActionID, (state.count(id, on: now) ?? 0) == 0 {
                try state.setCount(1, for: id, on: now)
            }
        }
    }
    @discardableResult
    func removeReview(_ id: UUID, audioOnly: Bool = false) -> Bool {
        guard let store else { return false }
        do {
            state = try store.removeReview(id, audioOnly: audioOnly)
            return true
        } catch {
            reload()
            self.error = error.localizedDescription
            return false
        }
    }
    func export() -> BackupDocument? {
        do { return BackupDocument(data: try store!.exportArchive()) }
        catch { self.error = error.localizedDescription; return nil }
    }
    func restore(_ data: Data) {
        do { try store?.restore(data); reload() }
        catch { self.error = error.localizedDescription }
    }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CycleError.invalidData }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
