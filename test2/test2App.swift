import SwiftUI
import UserNotifications

@main
struct test2App: App {
    let persistenceController = PersistenceController.shared
    init() {
        // Retire the old penalty reminder without changing the historical database.
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["daily-habit-reminder"])
        UNUserNotificationCenter.current().setBadgeCount(0)
    }
    var body: some Scene {
        WindowGroup {
            MainView(context: persistenceController.container.viewContext)
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
                .environment(\.locale, Locale(identifier: "ru_RU"))
        }
    }
}
