import SwiftUI

struct ReflectionReportView: View {
    @ObservedObject var model: CycleViewModel
    let start: Date
    let end: Date
    let cycle: Bool
    @State private var report: ReflectionReport?
    @State private var editor: ReviewRoute?
    @State private var expanded = Set<ReflectionTopic>()
    @State private var showAll = false

    var body: some View {
        Group {
            if let report {
                List {
                    Section {
                        Text(report.rangeLabel).font(.headline)
                        Text("Дней с отметками — \(report.activeDays) · записей — \(report.notes.count)")
                            .font(.subheadline).foregroundStyle(.secondary)
                        if let value = report.discipline {
                            LabeledContent("Дисциплина", value: percent(value))
                        }
                        if let value = report.completion {
                            LabeledContent("Выполнение плана", value: percent(value))
                        }
                        if report.plannedWeeks > 0 && cycle {
                            Text("Среднее по начавшимся неделям с планом · \(report.plannedWeeks)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if let step = report.nextStep {
                            Label(step, systemImage: "arrow.forward.circle").font(.subheadline).foregroundStyle(.teal)
                        }
                    } header: {
                        Text(end > Date() ? "Промежуточный итог" : "Итог")
                    }
                    if !report.totals.isEmpty {
                        Section("Отметки за период") {
                            ForEach(report.totals) { item in
                                LabeledContent(item.name, value: item.label)
                            }
                        }
                    }
                    AttentionSections(state: model.state, start: start, end: end)
                    if report.notes.isEmpty {
                        Section {
                            Text("Пока нет сохранённых заметок. Отметь занятие и нажми микрофон рядом с ним.")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        ForEach(ReflectionTopic.allCases, id: \.self) { topic in
                            if let points = report.groups[topic] {
                                excerpts(topic, points: points)
                            }
                        }
                        if !report.missingText.isEmpty {
                            Section("Аудио без расшифровки") {
                                Text("Эти записи можно прослушать или распознать повторно. В текстовую сводку они пока не вошли.")
                                    .font(.caption).foregroundStyle(.secondary)
                                ForEach(report.missingText) { note in sourceButton(note) }
                            }
                        }
                        Section {
                            DisclosureGroup("Все записи за период · \(report.notes.count)", isExpanded: $showAll) {
                                ForEach(report.notes) { note in sourceButton(note) }
                            }
                            NavigationLink {
                                AnalysisPreview(text: report.analysisText)
                            } label: { Label("Подготовить текст для ChatGPT", systemImage: "doc.on.doc") }
                            ShareLink(item: report.summary) {
                                Label("Поделиться текстом отчёта", systemImage: "square.and.arrow.up")
                            }
                        } footer: {
                            Text("Risora выбирает фразы из сохранённых записей на iPhone. Коснись фразы, чтобы открыть оригинал. Черновики доступны в дневнике.")
                        }
                    }
                    if !cycle && start <= Date() {
                        Button {
                            if let id = model.newReview(week: start) { editor = ReviewRoute(id: id) }
                        } label: { Label("Добавить свой итог недели", systemImage: "mic.fill") }
                    }
                }
            } else { ProgressView("Собираю записи…") }
        }
        .navigationTitle(cycle ? "Итоги 12 недель" : "Итоги недели")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editor) { ReviewEditor(model: model, id: $0.id) }
        .task(id: model.state) {
            let snapshot = model.state
            let startDate = start, endDate = end
            let result = await Task.detached(priority: .userInitiated) {
                ReflectionReport(state: snapshot, start: startDate, end: endDate)
            }.value
            if !Task.isCancelled { report = result }
        }
    }

    private func percent(_ value: Double) -> String {
        value.formatted(.percent.precision(.fractionLength(0)))
    }

    private func sourceButton(_ note: WeeklyReview) -> some View {
        Button { editor = ReviewRoute(id: note.id) } label: {
            Label(note.caption, systemImage: note.audioFile == nil ? "doc.text" : "waveform")
        }
    }

    private func excerpts(_ topic: ReflectionTopic, points: [ReflectionPoint]) -> some View {
        Section(topic.rawValue) {
            ForEach(Array(points.prefix(expanded.contains(topic) ? points.count : 3))) { point in
                VStack(alignment: .leading, spacing: 6) {
                    Button { editor = ReviewRoute(id: point.source.id) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(point.text).foregroundStyle(.primary)
                            Label(point.source.caption, systemImage: point.source.audioFile == nil ? "doc.text" : "waveform")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }.buttonStyle(.plain)
                    if topic == .question || topic == .resolved {
                        Button(topic == .question ? "Вопрос решён" : "Вернуть в открытые") {
                            model.updateReview(point.source.id) { note in
                                var resolved = Set(note.resolvedQuestions ?? [])
                                if topic == .question { resolved.insert(point.key) }
                                else { resolved.remove(point.key) }
                                note.resolvedQuestions = resolved.sorted()
                            }
                        }.buttonStyle(.borderless).font(.subheadline)
                    }
                }
            }
            if points.count > 3 {
                Button(expanded.contains(topic) ? "Свернуть" : "Показать все · \(points.count)") {
                    if expanded.contains(topic) { expanded.remove(topic) } else { expanded.insert(topic) }
                }
            }
        }
    }
}

private struct AnalysisPreview: View {
    @State var text: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Проверь текст и при желании убери личные детали. Затем скопируй и вставь в чат. Аудио в текст не включено.")
                .font(.subheadline).foregroundStyle(.secondary)
            TextEditor(text: $text)
                .padding(8).background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                .onChange(of: text) { copied = false }
            Button {
                UIPasteboard.general.setItems([["public.utf8-plain-text": text]],
                    options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(600)])
                copied = true
            } label: {
                Label(copied ? "Скопировано" : "Скопировать для чата", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .frame(maxWidth: .infinity)
            }.buttonStyle(.borderedProminent).disabled(text.isEmpty)
        }.padding().navigationTitle("Текст для разбора").navigationBarTitleDisplayMode(.inline)
    }
}
