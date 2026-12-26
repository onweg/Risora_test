//
//  NotificationService.swift
//  test2
//
//  Created by Arkadiy on 09.01.2026.
//

import Foundation
import UserNotifications
import UIKit

class NotificationService {
    static let shared = NotificationService()
    
    private let notificationPhrases = GentlePhrases.all
    
    private init() {}
    
    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if granted {
                print("Notification permission granted")
                self.scheduleDailyNotification()
            } else if let error = error {
                print("Notification permission error: \(error)")
            } else {
                print("Notification permission denied")
            }
        }
    }
    
    func scheduleDailyNotification() {
        let center = UNUserNotificationCenter.current()
        
        // Удаляем предыдущие уведомления
        center.removeAllPendingNotificationRequests()
        
        // Создаем уведомление на каждый день в 23:50
        let content = UNMutableNotificationContent()
        content.title = "Минута для себя"
        content.body = getRandomPhrase()
        content.sound = .default
        // Не устанавливаем badge, чтобы не создавать красный кружок на иконке
        // Если нужен badge, его лучше очищать при открытии приложения
        
        // Устанавливаем время: 23:50 каждый день
        var dateComponents = DateComponents()
        dateComponents.hour = 21
        dateComponents.minute = 0
        
        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        
        let request = UNNotificationRequest(
            identifier: "daily-habit-reminder",
            content: content,
            trigger: trigger
        )
        
        center.add(request) { error in
            if let error = error {
                print("Error scheduling notification: \(error)")
            } else {
                print("Daily notification scheduled for 23:50")
            }
        }
    }
    
    func updateNotificationContent() {
        // Обновляем содержимое уведомления с новой случайной фразой
        let center = UNUserNotificationCenter.current()
        
        center.getPendingNotificationRequests { requests in
            if let existingRequest = requests.first(where: { $0.identifier == "daily-habit-reminder" }),
               let trigger = existingRequest.trigger as? UNCalendarNotificationTrigger {
                
                // Удаляем старое уведомление
                center.removePendingNotificationRequests(withIdentifiers: ["daily-habit-reminder"])
                
                // Создаем новое с обновленной фразой
                let content = UNMutableNotificationContent()
                content.title = "Минута для себя"
                content.body = self.getRandomPhrase()
                content.sound = .default
                // Не устанавливаем badge, чтобы не создавать красный кружок на иконке
                // Если нужен badge, его лучше очищать при открытии приложения
                
                let request = UNNotificationRequest(
                    identifier: "daily-habit-reminder",
                    content: content,
                    trigger: trigger
                )
                
                center.add(request) { error in
                    if let error = error {
                        print("Error updating notification: \(error)")
                    } else {
                        print("Notification updated with new phrase")
                    }
                }
            } else {
                // Если уведомление не найдено, создаем новое
                self.scheduleDailyNotification()
            }
        }
    }
    
    private func getRandomPhrase() -> String {
        return notificationPhrases.randomElement() ?? "Можно спокойно отметить сделанное за день."
    }
    
    func checkNotificationStatus(completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            completion(settings.authorizationStatus == .authorized)
        }
    }
    
    func clearBadge() {
        // Очищаем badge на иконке приложения
        // Используем главный поток для обновления UI
        DispatchQueue.main.async {
            UIApplication.shared.applicationIconBadgeNumber = 0
            print("Badge cleared successfully")
        }
    }
}

