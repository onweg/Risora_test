import SwiftUI
import CoreData
import AVFoundation
import UniformTypeIdentifiers

private struct ReviewRemovalDialog: ViewModifier {
    @ObservedObject var model: CycleViewModel
    @Binding var pending: WeeklyReview?
    var onRemoved: () -> Void = {}

    func body(content: Content) -> some View {
        content.confirmationDialog("Удалить запись из дневника?", isPresented: Binding(
            get: { pending != nil }, set: { if !$0 { pending = nil } }
        ), titleVisibility: .visible, presenting: pending) { note in
            Button("Удалить", role: .destructive) {
                if model.removeReview(note.id) { onRemoved() }
            }
            Button("Отмена", role: .cancel) {}
        } message: { note in
            Text(note.audioFile == nil ? "Текст исчезнет из дневника и отчётов. Отметки сохранятся." :
                "Аудио и текст будут удалены. Отметки сохранятся.")
        }
    }
}

struct ReviewHistoryView: View {
    @ObservedObject var model: CycleViewModel
    @State private var selected: ReviewRoute?
    @State private var pendingRemoval: WeeklyReview?
    var body: some View {
        List(model.state.reviews.filter(\.hasContent).sorted { $0.createdAt > $1.createdAt }) { review in
            Button { selected = ReviewRoute(id: review.id) } label: {
                VStack(alignment: .leading) {
                    Text(review.caption)
                    if review.isDraft { Text("Черновик").font(.caption) }
                    Text(review.text.isEmpty ? "Голосовая запись" : review.text).lineLimit(2).foregroundStyle(.secondary)
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Удалить", role: .destructive) { pendingRemoval = review }
            }
        }.navigationTitle("Дневник")
            .modifier(ReviewRemovalDialog(model: model, pending: $pendingRemoval))
            .sheet(item: $selected) { ReviewEditor(model: model, id: $0.id) }
    }
}

struct ReviewEditor: View {
    @ObservedObject var model: CycleViewModel
    let id: UUID
    var autoRecord = false
    @State private var started = false
    @State private var pendingRemoval: WeeklyReview?
    @State private var removingAudio = false
    @StateObject private var recorder = VoiceReviewRecorder()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    private var review: WeeklyReview? { model.state.reviews.first { $0.id == id } }
    var body: some View {
        NavigationStack {
            Form {
                if let error = model.error { Text(error).font(.caption).foregroundStyle(.red) }
                Section {
                    if let session = review?.session {
                        Text(review?.caption ?? session.name).font(.headline)
                        Text("Что сделал? Что понял? Что осталось непонятным?")
                    } else {
                        Text("Что получилось? Что мешало? Какой следующий шаг?")
                    }
                    Text("Говори свободно. Достаточно одной мысли.").font(.caption)
                }
                Section("Голос") {
                    if recorder.preparing {
                        ProgressView("Подключаю микрофон…")
                    } else if recorder.recording {
                        Button("Остановить запись", role: .destructive) { recorder.stop() }
                    } else if let file = review?.audioFile {
                        Button { if let url = try? model.store?.audioURL(file) { recorder.play(url) } }
                        label: { Label(recorder.playing ? "Остановить" : "Прослушать", systemImage: "play.circle") }
                        if review?.text.isEmpty == true && !recorder.transcribing {
                            Button("Распознать ещё раз") {
                                Task {
                                    if let url = try? model.store?.audioURL(file) {
                                        await recorder.retry(url: url, onText: appendTranscript)
                                    }
                                }
                            }.disabled(recorder.playing)
                        }
                        if let url = try? model.store?.audioURL(file) { ShareLink("Поделиться аудио", item: url) }
                        Button("Удалить только аудио", role: .destructive) { removingAudio = true }
                            .disabled(review?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false)
                            .disabled(recorder.transcribing || recorder.playing)
                            .confirmationDialog("Удалить аудио и оставить текст?", isPresented: $removingAudio, titleVisibility: .visible) {
                                Button("Удалить аудио", role: .destructive) {
                                    let keepText = review?.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                                    if model.removeReview(id, audioOnly: keepText) {
                                        recorder.message = nil
                                        if !keepText { dismiss() }
                                    }
                                }
                                Button("Отмена", role: .cancel) {}
                            }
                    } else {
                        Button { Task { await startRecording() } } label: { Label("Начать запись", systemImage: "mic.fill") }
                    }
                    if recorder.transcribing { ProgressView("Распознаю на iPhone…") }
                    if let message = recorder.message { Text(message).font(.caption).foregroundStyle(.secondary) }
                    Text("До 5 минут на запись. Аудио остаётся на устройстве; распознавание — только если iPhone поддерживает его локально.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Текст · сохраняется автоматически") {
                    TextEditor(text: Binding(get: { review?.text ?? "" }, set: { text in model.updateReview(id) { $0.text = text } }))
                        .frame(minHeight: 180).accessibilityIdentifier("reviewText")
                }
                if let review, review.hasContent {
                    Section {
                        Button("Удалить запись", role: .destructive) { pendingRemoval = review }
                            .disabled(recorder.recording || recorder.preparing || recorder.transcribing || recorder.playing)
                    }
                }
            }
            .modifier(ReviewRemovalDialog(model: model, pending: $pendingRemoval, onRemoved: { dismiss() }))
            .navigationTitle(review?.session == nil ? "Итоги недели" : "После занятия")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() }.disabled(recorder.recording) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        recorder.stop()
                        if model.updateReview(id, { $0.isDraft = false }) { dismiss() }
                    }.disabled(recorder.recording || recorder.preparing || review?.hasContent != true)
                }
            }
        }
        .interactiveDismissDisabled(recorder.recording || recorder.transcribing)
        .task {
            if autoRecord && !started && review?.audioFile == nil {
                started = true
                await startRecording()
            }
        }
        .onDisappear { recorder.close(); model.discardEmptyReview(id) }
        .onChange(of: scenePhase) { _, phase in if phase != .active { recorder.stop() } }
    }
    private func appendTranscript(_ text: String) {
        model.updateReview(id) { review in
            review.text = review.text.isEmpty ? text : review.text + "\n\n" + text
        }
    }
    private func startRecording() async {
        do {
            let name = UUID().uuidString + ".m4a"
            guard let url = try model.store?.audioURL(name) else { throw CycleError.unavailable }
            await recorder.start(url: url, didStart: {
                model.updateReview(id) { $0.audioFile = name }
            }, onText: appendTranscript)
        } catch { model.error = error.localizedDescription }
    }
}
