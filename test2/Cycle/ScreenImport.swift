import Vision
import SwiftUI

struct ScreenImport: Identifiable {
    let id = UUID()
    let day: Date
    var rows: [Row]

    struct Row: Identifiable {
        let source: UsageSource
        var minutes: Int
        var selected = true
        var id: UUID { source.id }
    }
    struct Block {
        let text: String
        let box: CGRect
    }

    static func parse(_ data: Data, sources: [UsageSource]) throws -> [Row] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["ru-RU", "en-US"]
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(data: data, options: [:]).perform([request])
        let blocks = (request.results ?? []).compactMap { observation -> Block? in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            return Block(text: text, box: observation.boundingBox)
        }
        return match(blocks, sources: sources)
    }

    static func minutes(_ text: String) -> Int? {
        let raw = text.lowercased().filter { !$0.isWhitespace }
        guard !raw.isEmpty,
              let match = raw.wholeMatch(of: #/(?:([0-9]{1,2})(?:ч|h))?(?:([0-9]{1,4})(?:мин|м|min|m))?/#) else { return nil }
        let hours = Int(match.1 ?? "0") ?? 0
        let mins = Int(match.2 ?? "0") ?? 0
        let total = hours * 60 + mins
        guard (hours == 0 || mins < 60), (1...1440).contains(total) else { return nil }
        return total
    }

    static func match(_ blocks: [Block], sources: [UsageSource]) -> [Row] {
        func normalized(_ s: String) -> String {
            String(s.lowercased().filter { !$0.isWhitespace })
        }
        var result = [Row]()
        for source in sources where !source.archived {
            let name = source.website ? UsageLog.siteKey(source.name) : normalized(source.name)
            guard !name.isEmpty else { continue }
            let hosts = source.website && name == "youtube.com" ? UsageLog.youtubeHosts : [name]
            let candidates: [Int] = blocks.compactMap { block in
                let line = normalized(block.text)
                guard let host = hosts.first(where: { line.hasPrefix($0) }) else { return nil }
                if line != host { return minutes(String(line.dropFirst(host.count))) }
                // Match only the duration in this row, never the nearest unrelated app.
                let times = blocks.filter { other in
                    other.box.minX >= block.box.maxX &&
                    abs(other.box.midY - block.box.midY) <= max(block.box.height, other.box.height) * 0.75
                }.sorted { $0.box.minX < $1.box.minX }
                return minutes(times.map(\.text).joined())
            }
            if candidates.count == 1, let value = candidates.first {
                result.append(Row(source: source, minutes: value))
            }
        }
        return result
    }
}

struct ImportConfirmation: View {
    @ObservedObject var model: CycleViewModel
    @State var result: ScreenImport
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Проверь, что снимок сделан за один день и дата совпадает. Отмеченные значения заменят итоги этого дня. Повторный импорт не прибавит время дважды.")
                } header: { Text(CycleCalendar.label(result.day, format: "d MMM yyyy")) }
                ForEach($result.rows) { $row in
                    Section {
                        Toggle(row.source.name, isOn: $row.selected)
                        if row.selected {
                            Stepper(UsageRank.label(row.minutes * 60), value: $row.minutes, in: 1...1440)
                            if let old = model.state.usage?.record(row.id, on: result.day) {
                                Text("Было · \(UsageRank.label(old.seconds))").font(.caption)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Проверить время").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        if model.change({ state in
                            for row in result.rows where row.selected {
                                try state.usage?.setTotal(row.minutes * 60, for: row.id, on: result.day)
                            }
                        }) { dismiss() }
                    }.disabled(!result.rows.contains(where: \.selected))
                }
            }
        }
    }
}
