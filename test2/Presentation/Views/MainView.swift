import SwiftUI
import CoreData
import AVFoundation
import UniformTypeIdentifiers

struct MainView: View {
    @StateObject private var model: CycleViewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = 0
    @State private var review: ReviewRoute?
    @State private var displayedDay = CycleCalendar.day(Date())
    init(context: NSManagedObjectContext) {
        _model = StateObject(wrappedValue: CycleViewModel(context: context))
    }
    var body: some View {
        Group {
            if model.ready {
                TabView(selection: $tab) {
                    NavigationStack { TodayView(model: model, openReview: openReview) }
                        .tabItem { Label("Сегодня", systemImage: "checkmark.circle") }.tag(0)
                    NavigationStack { CycleProgressView(model: model, openReview: openReview) }
                        .tabItem { Label("12 недель", systemImage: "calendar") }.tag(1)
                    NavigationStack { CycleSettingsView(model: model) }
                        .tabItem { Label("Ещё", systemImage: "ellipsis.circle") }.tag(2)
                }
            } else {
                ContentUnavailableView {
                    Label("Не удалось открыть записи", systemImage: "externaldrive.badge.exclamationmark")
                } description: { Text("Существующие данные сохранены.") }
                actions: { Button("Повторить") { model.reload() } }
            }
        }
        .environmentObject(model.calendar)
        .tint(.teal)
        .sheet(item: $review) { route in ReviewEditor(model: model, id: route.id) }
        .alert("Risora", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("Понятно", role: .cancel) { model.error = nil }
        } message: { Text(model.error ?? "") }
        .onChange(of: scenePhase) { _, value in if value == .active { model.reload() } }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { now in
            if CycleCalendar.day(now) != displayedDay { displayedDay = CycleCalendar.day(now); model.reload() }
        }
        .onOpenURL { url in
            guard url.scheme == "risora" else { return }
            if url.host == "review", model.ready { tab = 1; openReview(Date()) }
            else { tab = 0 }
        }
    }
    private func openReview(_ week: Date) {
        if let id = model.newReview(week: week) { review = ReviewRoute(id: id) }
    }
}
struct ReviewRoute: Identifiable { let id: UUID }

