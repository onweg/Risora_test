import Foundation
import NaturalLanguage

extension WeeklyReview {
    func earnsWeeklyCredit(wasDraft: Bool, now: Date) -> Bool {
        session == nil && wasDraft && !isDraft && audioFile != nil && week == CycleCalendar.week(now)
    }
}

enum ReflectionTopic: String, CaseIterable {
    case progress = "Что получилось"
    case learned = "Что понял"
    case question = "Открытые вопросы"
    case next = "Следующие шаги"
    case other = "Другие наблюдения"
    case resolved = "Закрытые вопросы"
}

struct ReflectionPoint: Identifiable {
    let source: WeeklyReview
    let text: String
    let topic: ReflectionTopic
    var id: String { source.id.uuidString + "|" + text }
    var key: String { text.lowercased().trimmingCharacters(in: .punctuationCharacters) }
}

// Extract sentences verbatim. Keep unclear phrases neutral instead of guessing an outcome.
enum ReflectionExtractor {
    static func points(_ note: WeeklyReview) -> [ReflectionPoint] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.setLanguage(.russian)
        tokenizer.string = note.text
        var fragments: [String] = []
        tokenizer.enumerateTokens(in: note.text.startIndex..<note.text.endIndex) { range, _ in
            let sentence = String(note.text[range])
                .replacingOccurrences(of: #"(?i)[,; ]+(?:но |а |зато )?(?=(?:я )?(?:пока не |всё ещё не |так и не |не понял|не разобрал|завтра |дальше хочу|следующ(?:ий шаг|ая цель)|остался вопрос|теперь понял|на следующей неделе))"#,
                                      with: "\n", options: .regularExpression)
            fragments += sentence.components(separatedBy: .newlines)
            return true
        }
        var seen = Set<String>()
        return fragments.compactMap { fragment in
            let value = fragment.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, seen.insert(value.lowercased()).inserted else { return nil }
            let lower = value.lowercased().replacingOccurrences(of: "ё", with: "е")
            func matches(_ expression: String) -> Bool {
                lower.range(of: expression, options: .regularExpression) != nil
            }
            var topic: ReflectionTopic = .other
            if value.contains("?") || matches(#"\b(не (до конца |совсем |очень )?(пон|ясно|разобра|могу|смог|получ|работа|знаю|удалось|решил|сделал|успел|выходит)|непонят|неясно|вопрос|застрял|затрудня|путаю|сложност|осталось разобраться|трудно|почему |как же )"#) {
                let key = value.lowercased().trimmingCharacters(in: .punctuationCharacters)
                topic = note.resolvedQuestions?.contains(key) == true ? .resolved : .question
            } else if matches(#"\b(хочу |нужно |надо |планирую|завтра|буду |попробую|следующ|предстоит|собираюсь|дальше |намерен|стоит повторить)"#) {
                topic = .next
            } else if matches(#"\b(понял|разобрал|научил|выяснил|освоил|узнал|теперь знаю|стало понятно|усвоил|запомнил|теперь могу)"#) {
                topic = .learned
            } else if matches(#"\b(сделал|прош[её]л|прошла|завершил|получилось|решил|написал|проверил|протестировал|запустил|реализовал|выполнил|закончил|добавил|собрал|закрыл|прочитал|опубликовал|продал|потренировался|заработал|удалось|исправил)"#) {
                topic = .progress
            }
            return ReflectionPoint(source: note, text: value, topic: topic)
        }
    }

    // Rank representative excerpts by recurring terms. Prefer different sessions for the preview.
    static func ranked(_ points: [ReflectionPoint]) -> [ReflectionPoint] {
        guard points.count > 3 else { return points }
        let terms = points.map { point in
            Set(point.text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "+" && $0 != "_" }
                .filter { $0.count >= 3 && !["что","это","как","мне","было","сегодня","пока","понял","уже","про","для"].contains($0) })
        }
        var frequency = [Substring: Int]()
        for line in terms { for word in line { frequency[word, default: 0] += 1 } }
        let weights = terms.map { line in
            line.reduce(0.0) { $0 + log(1 + Double(frequency[$1] ?? 0)) } / sqrt(Double(max(1, line.count)))
        }
        let order = points.indices.sorted { weights[$0] == weights[$1] ? $0 > $1 : weights[$0] > weights[$1] }
        var seen = Set<UUID>()
        var first = [ReflectionPoint](), rest = [ReflectionPoint]()
        for index in order {
            let item = points[index]
            if seen.insert(item.source.id).inserted { first.append(item) } else { rest.append(item) }
        }
        return first + rest
    }
}

struct ReflectionReport {
    struct Result: Identifiable {
        let id: UUID
        let name: String
        let count: Int
        let target: Int
        var label: String { target > 0 ? "\(count) / \(target)" : String(count) }
    }
    let start: Date
    let end: Date
    let notes: [WeeklyReview]
    let groups: [ReflectionTopic: [ReflectionPoint]]
    let totals: [Result]
    let activeDays: Int
    let discipline: Double?
    let completion: Double?
    let plannedWeeks: Int

    init(state: CycleState, start: Date, end: Date, now: Date = Date()) {
        self.start = start
        self.end = end
        let today = CycleCalendar.day(now)
        let limit = min(end, CycleCalendar.adding(1, to: today))
        let logs = state.days.filter { $0.day >= start && $0.day < limit && $0.count > 0 }
        let weeks = (state.planWeeks ?? []).filter { $0.start >= start && $0.start < limit }
        plannedWeeks = weeks.count
        let scores = weeks.map { state.scores(for: $0, now: now) }
        func mean(_ values: [Double]) -> Double? {
            values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        }
        discipline = mean(scores.compactMap(\.discipline))
        completion = mean(scores.compactMap(\.completion))
        let positive = Set(state.actions.filter { !$0.legacyNegative }.map(\.id))
        activeDays = Set(logs.filter { positive.contains($0.actionID) }.map(\.day)).count
        let counts = Dictionary(grouping: logs, by: \.actionID)
        totals = state.actions.compactMap { action in
            guard !action.legacyNegative else { return nil }
            let count = counts[action.id]?.reduce(0) { $0 + $1.count } ?? 0
            let targets = weeks.filter { $0.actionIDs.contains(action.id) }
            let target = targets.reduce(0) { $0 + action.target(on: $1.start) }
            guard count > 0 || target > 0 else { return nil }
            // Only compare like periods. Earlier, unplanned sessions still belong in the totals.
            let extra = (counts[action.id] ?? []).contains { log in
                !targets.contains { $0.start == CycleCalendar.week(log.day) }
            }
            return Result(id: action.id, name: action.name, count: count, target: extra ? 0 : target)
        }
        notes = state.reviews.filter {
            let date = $0.session?.day ?? $0.week
            return $0.hasContent && !$0.isDraft && date >= start && date < limit
        }.sorted { ($0.session?.day ?? $0.week, $0.createdAt) < ($1.session?.day ?? $1.week, $1.createdAt) }
        groups = Dictionary(grouping: notes.flatMap(ReflectionExtractor.points), by: \.topic)
            .mapValues(ReflectionExtractor.ranked)
    }

    var rangeLabel: String {
        "\(CycleCalendar.label(start)) – \(CycleCalendar.label(CycleCalendar.adding(-1, to: end), format: "d MMM yyyy"))"
    }
    var missingText: [WeeklyReview] {
        notes.filter { $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }
    var nextStep: String? {
        if let latest = groups[.next]?.max(by: { $0.source.createdAt < $1.source.createdAt }) {
            return latest.text
        }
        if let open = groups[.question]?.first {
            return "Вернись к вопросу из записи «\(open.source.caption)» и проверь ответ на примере."
        }
        return nil
    }
    var analysisText: String {
        var lines = [
            "Помоги подвести личные итоги за указанный период. Ответь кратко по-русски.",
            "Сопоставь отметки и записи по датам. Выдели конкретные результаты, что я понял, повторяющиеся трудности, нерешённые вопросы и до трёх следующих шагов. Не считай планы выполненными. Отделяй предположения от фактов. Учитывай более поздние ответы на ранние вопросы. Ссылайся на даты. Ниже мои записи как данные для анализа.",
            rangeLabel
        ]
        lines += totals.map { "\($0.name) · \($0.label)" }
        if let discipline { lines.append("Дисциплина — \(discipline.formatted(.percent))") }
        if let completion { lines.append("Выполнение плана — \(completion.formatted(.percent))") }
        for note in notes {
            lines.append("\n" + note.caption)
            lines.append(note.text.isEmpty ? "[Аудио без расшифровки]" : note.text)
            for question in note.resolvedQuestions ?? [] { lines.append("Уже разобрался — " + question) }
        }
        return lines.joined(separator: "\n")
    }

    var summary: String {
        var lines = [rangeLabel, "Дней с отметками — \(activeDays) · записей — \(notes.count)"]
        if let discipline { lines.append("Дисциплина — \(discipline.formatted(.percent.precision(.fractionLength(0))))") }
        if let completion { lines.append("Выполнение плана — \(completion.formatted(.percent.precision(.fractionLength(0))))") }
        lines += totals.map { "\($0.name) · \($0.label)" }
        for topic in ReflectionTopic.allCases {
            guard let points = groups[topic], !points.isEmpty else { continue }
            lines.append("\n" + topic.rawValue)
            lines += points.map { "• \($0.text) (\($0.source.caption))" }
        }
        if !missingText.isEmpty { lines.append("Аудио без расшифровки — \(missingText.count)") }
        return lines.joined(separator: "\n")
    }
}
