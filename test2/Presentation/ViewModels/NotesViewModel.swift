//
//  NotesViewModel.swift
//  test2
//
//  Created by Arkadiy on 12.03.2026.
//

import Foundation
import SwiftUI

@MainActor
class NotesViewModel: ObservableObject {
    struct NoteItem: Identifiable {
        let id: UUID
        let title: String
        let comment: String
        let dueDate: Date
        let reminderBeforeMinutes: Int?
        let createdAt: Date
    }
    
    @Published var notes: [NoteItem] = []
    @Published var showingAddNote: Bool = false
    @Published var noteToEdit: NoteItem?
    
    private let habitRepository: HabitRepositoryProtocol
    private let habitCommentRepository: HabitCommentRepositoryProtocol
    
    nonisolated init(
        habitRepository: HabitRepositoryProtocol,
        habitCommentRepository: HabitCommentRepositoryProtocol
    ) {
        self.habitRepository = habitRepository
        self.habitCommentRepository = habitCommentRepository
        
        Task { @MainActor in
            self.loadData()
        }
    }
    
    func loadData() {
        let noteHabits = habitRepository.getAllHabitsRaw()
            .filter { $0.isNote }
        
        notes = noteHabits
            .map { habit in
                let comment = habitCommentRepository.getComments(habitId: habit.id).last?.text ?? ""
                return NoteItem(
                    id: habit.id,
                    title: habit.name,
                    comment: comment,
                    dueDate: habit.startDate ?? habit.createdAt,
                    reminderBeforeMinutes: habit.reminderBeforeMinutes,
                    createdAt: habit.createdAt
                )
            }
            .sorted { $0.dueDate < $1.dueDate }
        
        rescheduleNoteNotifications()
    }
    
    func createNote(
        title: String,
        comment: String,
        dueDate: Date,
        reminderEnabled: Bool,
        reminderBeforeMinutes: Int?
    ) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        
        let noteId = UUID()
        let normalizedReminder = reminderEnabled ? (reminderBeforeMinutes ?? 5) : nil
        
        let notificationTime: Date? = {
            guard let before = normalizedReminder else { return nil }
            return Calendar.current.date(byAdding: .minute, value: -before, to: dueDate)
        }()
        
        let notifHour = notificationTime.map { Calendar.current.component(.hour, from: $0) }
        let notifMinute = notificationTime.map { Calendar.current.component(.minute, from: $0) }
        
        let noteHabit = HabitModel(
            id: noteId,
            name: trimmedTitle,
            type: .good,
            xpValue: 0,
            isTask: true,
            isNote: true,
            createdAt: Date(),
            targetType: .daily,
            targetValue: 1,
            dailyTarget: 1,
            weeklyTarget: 0,
            proportionalReward: false,
            activeWeekdays: Set(1...7),
            startDate: dueDate,
            endDate: dueDate,
            themeId: nil,
            notificationHour: notifHour,
            notificationMinute: notifMinute,
            allowedStartHour: Calendar.current.component(.hour, from: dueDate),
            allowedStartMinute: Calendar.current.component(.minute, from: dueDate),
            allowedEndHour: nil,
            allowedEndMinute: nil,
            durationMinutes: nil,
            travelTimeMinutes: nil,
            reminderBeforeMinutes: normalizedReminder
        )
        
        do {
            try habitRepository.createHabit(noteHabit)
            let trimmedComment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedComment.isEmpty {
                try habitCommentRepository.addComment(habitId: noteId, text: trimmedComment)
            }
            loadData()
        } catch {
            print("Error creating note: \(error)")
        }
    }
    
    func updateNote(
        noteId: UUID,
        title: String,
        comment: String,
        dueDate: Date,
        reminderEnabled: Bool,
        reminderBeforeMinutes: Int?
    ) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        
        guard let existing = habitRepository.getAllHabitsRaw().first(where: { $0.id == noteId && $0.isNote }) else {
            return
        }
        
        let normalizedReminder = reminderEnabled ? (reminderBeforeMinutes ?? 5) : nil
        
        let notificationTime: Date? = {
            guard let before = normalizedReminder else { return nil }
            return Calendar.current.date(byAdding: .minute, value: -before, to: dueDate)
        }()
        
        let notifHour = notificationTime.map { Calendar.current.component(.hour, from: $0) }
        let notifMinute = notificationTime.map { Calendar.current.component(.minute, from: $0) }
        
        let updatedNote = HabitModel(
            id: existing.id,
            name: trimmedTitle,
            type: existing.type,
            xpValue: 0,
            isTask: true,
            isNote: true,
            createdAt: existing.createdAt,
            targetType: existing.targetType,
            targetValue: existing.targetValue,
            dailyTarget: existing.dailyTarget,
            weeklyTarget: existing.weeklyTarget,
            proportionalReward: existing.proportionalReward,
            sortOrder: existing.sortOrder,
            activeWeekdays: existing.activeWeekdays,
            startDate: dueDate,
            endDate: dueDate,
            themeId: existing.themeId,
            notificationHour: notifHour,
            notificationMinute: notifMinute,
            allowedStartHour: Calendar.current.component(.hour, from: dueDate),
            allowedStartMinute: Calendar.current.component(.minute, from: dueDate),
            allowedEndHour: nil,
            allowedEndMinute: nil,
            durationMinutes: existing.durationMinutes,
            travelTimeMinutes: existing.travelTimeMinutes,
            reminderBeforeMinutes: normalizedReminder
        )
        
        do {
            try habitRepository.updateHabit(updatedNote)
            try habitCommentRepository.deleteComments(habitId: noteId)
            let trimmedComment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedComment.isEmpty {
                try habitCommentRepository.addComment(habitId: noteId, text: trimmedComment)
            }
            loadData()
        } catch {
            print("Error updating note: \(error)")
        }
    }
    
    func deleteNote(_ noteId: UUID) {
        do {
            try habitCommentRepository.deleteComments(habitId: noteId)
            try habitRepository.hardDeleteHabit(noteId)
            loadData()
        } catch {
            print("Error deleting note: \(error)")
        }
    }
    
    private func rescheduleNoteNotifications() {
        let noteHabits = habitRepository.getAllHabitsRaw().filter { $0.isNote }
        NotificationService.shared.rescheduleNoteReminders(notes: noteHabits) { [weak self] noteId in
            self?.habitCommentRepository.getComments(habitId: noteId).last?.text
        }
    }
}

