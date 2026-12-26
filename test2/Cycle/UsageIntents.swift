import AppIntents
import Foundation

struct TrackedAppEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Приложение Risora"
    static var defaultQuery = TrackedAppQuery()
    let id: UUID
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct TrackedAppQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [TrackedAppEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }
    func suggestedEntities() async throws -> [TrackedAppEntity] {
        let sources = try CycleStore.shared().read().usage?.sources ?? []
        return sources.filter { !$0.archived && !$0.website }.map { TrackedAppEntity(id: $0.id, name: $0.name) }
    }
}

struct StartUsageIntent: AppIntent {
    static var title: LocalizedStringResource = "Начать замер в Risora"
    static var openAppWhenRun = false
    @Parameter(title: "Приложение") var app: TrackedAppEntity
    static var parameterSummary: some ParameterSummary { Summary("Начать замер \(\.$app)") }
    func perform() async throws -> some IntentResult {
        try CycleStore.shared().update { $0.usage?.event(app.id, opening: true) }
        return .result()
    }
}

struct StopUsageIntent: AppIntent {
    static var title: LocalizedStringResource = "Завершить замер в Risora"
    static var openAppWhenRun = false
    @Parameter(title: "Приложение") var app: TrackedAppEntity
    static var parameterSummary: some ParameterSummary { Summary("Завершить замер \(\.$app)") }
    func perform() async throws -> some IntentResult {
        try CycleStore.shared().update { $0.usage?.event(app.id, opening: false) }
        return .result()
    }
}
