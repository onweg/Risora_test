import Foundation

// One calendar for the app, widgets and saved day keys, independent of device travel.
enum CycleCalendar {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Moscow")!
        c.firstWeekday = 2
        return c
    }
    static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }
    static func day(_ date: Date) -> Date { calendar.startOfDay(for: date) }
    static func adding(_ days: Int, to date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date)!
    }
    static func week(_ date: Date) -> Date {
        let offset = (calendar.component(.weekday, from: date) + 5) % 7
        return adding(-offset, to: day(date))
    }
    static func label(_ date: Date, format: String = "d MMM") -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = format
        return f.string(from: date)
    }
}

struct TwelveWeekCycle: Codable, Identifiable, Equatable {
    var id = UUID()
    var start: Date
    var end: Date { CycleCalendar.adding(84, to: start) } // exclusive
    var lastDay: Date { CycleCalendar.adding(-1, to: end) }
    func contains(_ date: Date) -> Bool { date >= start && date < end }
    func weekNumber(on date: Date) -> Int {
        let days = CycleCalendar.calendar.dateComponents([.day], from: start, to: CycleCalendar.day(date)).day ?? 0
        return min(12, max(1, days / 7 + 1))
    }
    func elapsed(on date: Date) -> Double {
        min(1, max(0, date.timeIntervalSince(start) / end.timeIntervalSince(start)))
    }
    func title(on date: Date) -> String {
        if date < start { return "Начало \(CycleCalendar.label(start))" }
        if date >= end { return "12 недель завершены" }
        return "Неделя \(weekNumber(on: date)) из 12"
    }
}

struct WeeklyTarget: Codable, Equatable {
    var from: Date
    var count: Int
    // Monday through Sunday. No fixed days means a flexible weekly goal.
    var daily: [Int]?
    var detail: String?
}
struct CycleAction: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var createdAt = Date()
    var archived = false
    var legacyNegative = false
    var removedOn: Date?
    var widgetAlias: String?
    var hideFromWidget: Bool?
    var targets: [WeeklyTarget]
    func rule(on date: Date) -> WeeklyTarget? {
        targets.filter { $0.from <= date }.max(by: { $0.from < $1.from })
    }
    func target(on date: Date) -> Int {
        rule(on: date)?.count ?? 0
    }
}
struct ActionDay: Codable, Equatable {
    var actionID: UUID
    var day: Date
    var count: Int // zero = explicitly not done; missing record = unknown
}
struct MoneyEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var kopecks: Int64 // positive income, negative expense
    var comment: String
}
struct SessionReference: Codable, Equatable {
    let actionID: UUID
    let name: String
    let day: Date
    let number: Int
}

struct WeeklyReview: Codable, Identifiable, Equatable {
    var id = UUID()
    var week: Date
    var createdAt = Date()
    var text = ""
    var audioFile: String?
    var isDraft = true
    var session: SessionReference?
    var resolvedQuestions: [String]?

    var hasContent: Bool { audioFile != nil || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var caption: String {
        if let session {
            return "\(session.name) · \(CycleCalendar.label(session.day)) · №\(session.number)"
        }
        return "Неделя с \(CycleCalendar.label(week, format: "d MMM yyyy"))"
    }
}
struct CyclePreferences: Codable, Equatable {
    var showPhrase = true
    var favoritePhrases: [String] = []
    var moneyActionID: UUID?
}
struct CycleState: Codable, Equatable {
    var version = 2
    var legacyImported = false
    var cycles = [TwelveWeekCycle(start: CycleCalendar.date(2026, 11, 9))]
    var actions: [CycleAction] = []
    var pinnedIDs: [UUID] = []
    var days: [ActionDay] = []
    var money: [MoneyEntry] = []
    var reviews: [WeeklyReview] = []
    var preferences = CyclePreferences()
    var usage: UsageLog?
    var calendarPlan: CalendarPlan?
    var planWeeks: [PlanWeek]?
    var currentCycle: TwelveWeekCycle { cycles.max(by: { $0.start < $1.start })! }
    var pinned: [CycleAction] {
        pinnedIDs.compactMap { id in actions.first { $0.id == id && !$0.archived } }
    }
    func count(_ id: UUID, on date: Date) -> Int? {
        days.first { $0.actionID == id && $0.day == CycleCalendar.day(date) }?.count
    }
    func count(_ id: UUID, from: Date, to: Date) -> Int {
        days.filter { $0.actionID == id && $0.day >= from && $0.day < to }.reduce(0) { $0 + $1.count }
    }
    mutating func setCount(_ count: Int?, for id: UUID, on date: Date, now: Date = Date()) throws {
        guard canLog(id, on: date, now: now) else { throw PlanError.closedDay }
        guard actions.contains(where: { $0.id == id }), count == nil || (0...100000).contains(count!) else {
            throw CycleError.invalidData
        }
        let day = CycleCalendar.day(date)
        days.removeAll { $0.actionID == id && $0.day == day }
        if let count { days.append(ActionDay(actionID: id, day: day, count: count)) }
    }
    mutating func pin(_ id: UUID, enabled: Bool) throws {
        pinnedIDs.removeAll { $0 == id }
        if enabled {
            guard pinnedIDs.count < 3 else { throw CycleError.pinLimit }
            guard actions.contains(where: { $0.id == id && !$0.archived }) else { throw CycleError.invalidData }
            pinnedIDs.append(id)
        }
    }
    func validate() throws {
        let ids = Set(actions.map(\.id))
        guard (1...2).contains(version), !cycles.isEmpty,
              Set(cycles.map(\.id)).count == cycles.count,
              ids.count == actions.count, pinnedIDs.count <= 3,
              Set(pinnedIDs).count == pinnedIDs.count,
              pinnedIDs.allSatisfy({ id in actions.contains { $0.id == id && !$0.archived } }),
              actions.allSatisfy({ ($0.removedOn == nil || $0.archived) && !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                  !$0.targets.isEmpty && $0.targets.allSatisfy { (1...100000).contains($0.count) } }),
              days.allSatisfy({ ids.contains($0.actionID) && (0...100000).contains($0.count) && $0.day == CycleCalendar.day($0.day) }),
              Set(days.map { "\($0.actionID):\($0.day.timeIntervalSince1970)" }).count == days.count,
              Set(money.map(\.id)).count == money.count,
              money.allSatisfy({ $0.kopecks != 0 && $0.kopecks >= -MoneyAmount.maximum && $0.kopecks <= MoneyAmount.maximum }),
              money.count <= 100000,
              Set(reviews.map(\.id)).count == reviews.count,
              reviews.allSatisfy({ $0.audioFile == nil || CycleStore.validAudioName($0.audioFile!) }),
              cycles.allSatisfy({ $0.start == CycleCalendar.day($0.start) }),
              preferences.moneyActionID == nil || ids.contains(preferences.moneyActionID!) else { throw CycleError.invalidData }
        for review in reviews {
            if let session = review.session {
                guard ids.contains(session.actionID), session.number > 0,
                      session.day == CycleCalendar.day(session.day),
                      review.week == CycleCalendar.week(session.day) else { throw CycleError.invalidData }
            }
        }
        try usage?.validate()
        try validatePlan()
        try calendarPlan?.validate(actionIDs: ids)
        let sorted = cycles.sorted { $0.start < $1.start }
        for pair in zip(sorted, sorted.dropFirst()) where pair.0.end > pair.1.start { throw CycleError.invalidData }
    }
}

enum CycleError: LocalizedError {
    case unavailable, invalidData, pinLimit, missingAudio
    var errorDescription: String? {
        switch self {
        case .unavailable: return "Не удалось открыть общее хранилище приложения и виджетов. Проверьте подпись приложения с App Groups."
        case .invalidData: return "Не удалось прочитать данные. Исходный файл сохранён."
        case .pinLimit: return "На главном экране можно закрепить до трёх действий."
        case .missingAudio: return "Не найден один из аудиофайлов. Экспорт отменён, чтобы не потерять запись."
        }
    }
}

enum MoneyAmount {
    static let maximum: Int64 = 100_000_000_00
    static func parse(_ text: String) -> Int64? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), !parts[0].isEmpty,
              parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              parts.count == 1 || (1...2).contains(parts[1].count),
              let whole = Int64(parts[0]), whole <= maximum / 100 else { return nil }
        let decimals = parts.count == 2 ? Int64(String(parts[1]).padding(toLength: 2, withPad: "0", startingAt: 0))! : 0
        let result = whole * 100 + decimals
        return result > 0 && result <= maximum ? result : nil
    }
    static func label(_ value: Int64) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.numberStyle = .currency
        f.currencyCode = "RUB"
        return f.string(from: NSDecimalNumber(value: value).dividing(by: 100)) ?? "—"
    }
}

struct CycleArchive: Codable {
    var state: CycleState
    var audio: [String: Data]
}

// Coordinated read-modify-write prevents an extension and app overwriting each other's changes.
final class CycleStore {
    static let group = "group.com.risora.widget"
    private static let localLock = NSRecursiveLock()
    let directory: URL
    var stateURL: URL { directory.appendingPathComponent("cycle-state.json") }
    var audioDirectory: URL { directory.appendingPathComponent("Recordings", isDirectory: true) }
    init(directory: URL) { self.directory = directory }
    static func shared() throws -> CycleStore {
        guard let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else {
            throw CycleError.unavailable
        }
        return CycleStore(directory: url.appendingPathComponent("TwelveWeeks", isDirectory: true))
    }
    static func validAudioName(_ name: String) -> Bool {
        name.hasSuffix(".m4a") && UUID(uuidString: String(name.dropLast(4))) != nil
    }
    func audioURL(_ name: String) throws -> URL {
        guard Self.validAudioName(name) else { throw CycleError.invalidData }
        try FileManager.default.createDirectory(at: audioDirectory, withIntermediateDirectories: true)
        return audioDirectory.appendingPathComponent(name)
    }
    private func readUncoordinated(_ url: URL) throws -> CycleState {
        guard FileManager.default.fileExists(atPath: url.path) else { return CycleState() }
        let state = try JSONDecoder().decode(CycleState.self, from: Data(contentsOf: url))
        try state.validate()
        return state
    }
    func read() throws -> CycleState {
        try coordinated(writing: false) { try self.readUncoordinated($0) }
    }
    @discardableResult
    func update(_ change: (inout CycleState) throws -> Void) throws -> CycleState {
        try coordinated(writing: true) { url in
            var state = try self.readUncoordinated(url)
            let previousVersion = state.version
            try change(&state)
            state.version = 2
            try state.validate()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            if previousVersion < 2 && FileManager.default.fileExists(atPath: url.path) {
                let backup = self.directory.appendingPathComponent("state-before-calendar-v2.json")
                if !FileManager.default.fileExists(atPath: backup.path) {
                    try Data(contentsOf: url).write(to: backup, options: .atomic)
                }
            }
            try encoder.encode(state).write(to: url, options: .atomic)
            return state
        }
    }
    private func coordinated<T>(writing: Bool, _ body: (URL) throws -> T) throws -> T {
        Self.localLock.lock()
        defer { Self.localLock.unlock() }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let coordinator = NSFileCoordinator()
        var coordinationError: NSError?
        var result: Result<T, Error>?
        if writing {
            coordinator.coordinate(writingItemAt: stateURL, options: [], error: &coordinationError) { coordinatedURL in
                result = Result { try body(coordinatedURL) }
            }
        } else {
            coordinator.coordinate(readingItemAt: stateURL, options: [], error: &coordinationError) { coordinatedURL in
                result = Result { try body(coordinatedURL) }
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw CycleError.unavailable }
        return try result.get()
    }
    // Commit the diary change before removing the audio. Other entries may still use the file.
    func removeReview(_ id: UUID, audioOnly: Bool = false) throws -> CycleState {
        var file: String?
        let state = try update { state in
            guard let index = state.reviews.firstIndex(where: { $0.id == id }) else { return }
            file = state.reviews[index].audioFile
            if audioOnly {
                state.reviews[index].audioFile = nil
            } else {
                state.reviews.remove(at: index)
            }
        }
        if let file, !state.reviews.contains(where: { $0.audioFile == file }) {
            let url = try audioURL(file)
            if FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
        }
        return state
    }

    func exportArchive() throws -> Data {
        let state = try read()
        var audio: [String: Data] = [:]
        for name in Set(state.reviews.compactMap(\.audioFile)) {
            let url = try audioURL(name)
            guard FileManager.default.fileExists(atPath: url.path) else { throw CycleError.missingAudio }
            audio[name] = try Data(contentsOf: url)
        }
        return try JSONEncoder().encode(CycleArchive(state: state, audio: audio))
    }
    func restore(_ data: Data) throws {
        let archive = try JSONDecoder().decode(CycleArchive.self, from: data)
        try archive.state.validate()
        guard archive.audio.keys.allSatisfy(Self.validAudioName),
              archive.state.reviews.compactMap(\.audioFile).allSatisfy({ archive.audio[$0] != nil }) else {
            throw CycleError.invalidData
        }
        // New names keep the current recordings intact if a restore is interrupted.
        var state = archive.state
        state.version = 2
        var names: [String: String] = [:]
        for (old, bytes) in archive.audio {
            let name = UUID().uuidString + ".m4a"
            try bytes.write(to: audioURL(name), options: .atomic)
            names[old] = name
        }
        for i in state.reviews.indices {
            if let old = state.reviews[i].audioFile { state.reviews[i].audioFile = names[old] }
        }
        // Keep the entire previous state and its audio before replacing it.
        try coordinated(writing: true) { url in
            if FileManager.default.fileExists(atPath: url.path) {
                let backup = self.directory.appendingPathComponent("before-restore-\(UUID().uuidString).json")
                try Data(contentsOf: url).write(to: backup, options: .atomic)
            }
            try JSONEncoder().encode(state).write(to: url, options: .atomic)
        }
    }
}

enum GentlePhrases {
    // Original reminders, not attributed quotations from the book.
    static let all = [
        "Сегодня достаточно одного небольшого шага.",
        "Пауза — часть пути. Продолжить можно с того места, где ты сейчас.",
        "Отмечай сделанное: маленькие действия тоже имеют вес.",
        "План можно менять. Пройденное остаётся с тобой.",
        "Итоги недели — повод заметить опыт, а не поставить себе оценку.",
        "Выбери посильный шаг и оставь время на отдых."
    ]
    static func today(_ date: Date) -> String {
        let day = CycleCalendar.calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        return all[day % all.count]
    }
}
