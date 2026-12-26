import SwiftUI
import CoreData
import AVFoundation
import UniformTypeIdentifiers

struct TodayView: View {
    @ObservedObject var model: CycleViewModel
    let openReview: (Date) -> Void
    @State private var speaker = AVSpeechSynthesizer()
    var body: some View {
        List {
            Section {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    let cycle = model.state.currentCycle
                    VStack(alignment: .leading, spacing: 10) {
                        Text(cycle.title(on: context.date)).font(.title2.bold())
                        Text("\(CycleCalendar.label(cycle.start)) — \(CycleCalendar.label(cycle.lastDay, format: "d MMM yyyy"))")
                            .font(.subheadline).foregroundStyle(.secondary)
                        ProgressView(value: cycle.elapsed(on: context.date)).accessibilityLabel("Время цикла")
                        if let week = model.state.plan(on: context.date) {
                            WeekScoreView(state: model.state, week: week)
                            if !week.focus.isEmpty { Text(week.focus).font(.subheadline) }
                        }
                    }.padding(.vertical, 6)
                }
            }
            if let weeks = model.state.planWeeks, let first = weeks.first, let last = weeks.last {
                let current = model.state.plan(on: Date())
                let upcoming = Date() < first.start
                Section {
                    NavigationLink {
                        PlanBrowser(model: model, start: current?.start ?? (upcoming ? first.start : last.start))
                    } label: {
                        Label(upcoming ? "План с \(CycleCalendar.label(first.start))" : "Мой план", systemImage: "list.bullet.clipboard")
                    }
                    if upcoming && !first.focus.isEmpty { Text(first.focus).font(.subheadline).foregroundStyle(.secondary) }
                }
            }
            Section("Сегодня") {
                if model.state.pinned.isEmpty {
                    Text("Выбери до трёх действий, которые хочешь видеть здесь.").foregroundStyle(.secondary)
                    NavigationLink("Настроить действия") { ActionsView(model: model) }
                } else {
                    let due = model.state.actions.filter { action in
                        !action.archived && !action.legacyNegative && !model.state.pinnedIDs.contains(action.id) &&
                        (action.rule(on: Date())?.due(on: Date()) ?? 0) > 0
                    }
                    ForEach(model.state.pinned + due) { action in
                        ActionCounterRow(model: model, action: action, date: Date())
                    }
                    NavigationLink("Все действия") { ActionsView(model: model) }
                }
            }
            CalendarTodaySection(model: model)
            Section {
                Button { openReview(Date()) } label: {
                    Label("Записать голосом", systemImage: "mic.fill").font(.headline).padding(.vertical, 6)
                }.accessibilityIdentifier("voiceReview")
                NavigationLink { MoneyView(model: model) } label: { Label("Доходы и расходы", systemImage: "rublesign.circle") }
            }
            if model.state.preferences.showPhrase {
                let phrase = GentlePhrases.today(Date())
                Section("Напоминание для себя") {
                    Text(phrase).font(.body)
                    HStack {
                        Button {
                            model.change { state in
                                if state.preferences.favoritePhrases.contains(phrase) { state.preferences.favoritePhrases.removeAll { $0 == phrase } }
                                else { state.preferences.favoritePhrases.append(phrase) }
                            }
                        } label: {
                            Label("Сохранить", systemImage: model.state.preferences.favoritePhrases.contains(phrase) ? "heart.fill" : "heart")
                        }
                        Spacer()
                        Button {
                            if speaker.isSpeaking { speaker.stopSpeaking(at: .immediate) }
                            else {
                                let speech = AVSpeechUtterance(string: phrase)
                                speech.voice = AVSpeechSynthesisVoice(language: "ru-RU")
                                speaker.speak(speech)
                            }
                        } label: { Label("Слушать", systemImage: "speaker.wave.2") }
                    }.buttonStyle(.borderless).font(.caption)
                }
            }
        }
        .navigationTitle("Сегодня")
        .onDisappear { speaker.stopSpeaking(at: .immediate) }
    }
}

