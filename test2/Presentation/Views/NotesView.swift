//
//  NotesView.swift
//  test2
//
//  Created by Arkadiy on 12.03.2026.
//

import SwiftUI

struct NotesView: View {
    @StateObject private var viewModel: NotesViewModel
    
    init(viewModel: NotesViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }
    
    var body: some View {
        NavigationView {
            Group {
                if viewModel.notes.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "note.text")
                            .font(.system(size: 50))
                            .foregroundColor(.gray)
                        Text("Нет заметок")
                            .font(.headline)
                            .foregroundColor(.gray)
                        Text("Добавьте первую заметку")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(viewModel.notes) { note in
                            Button {
                                viewModel.noteToEdit = note
                            } label: {
                                NoteRow(note: note)
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                let note = viewModel.notes[index]
                                viewModel.deleteNote(note.id)
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Заметки")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        viewModel.showingAddNote = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $viewModel.showingAddNote, onDismiss: {
                viewModel.loadData()
            }) {
                AddNoteView(viewModel: viewModel)
            }
            .sheet(item: $viewModel.noteToEdit, onDismiss: {
                viewModel.loadData()
            }) { note in
                AddNoteView(viewModel: viewModel, editingNote: note)
            }
            .onAppear {
                viewModel.loadData()
            }
        }
    }
}

private struct NoteRow: View {
    let note: NotesViewModel.NoteItem
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(note.title)
                .font(.headline)
            
            if !note.comment.isEmpty {
                Text(note.comment)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .lineLimit(3)
            }
            
            HStack(spacing: 8) {
                Label(formatDateTime(note.dueDate), systemImage: "calendar")
                    .font(.caption)
                    .foregroundColor(.secondary)
                
                if let reminder = note.reminderBeforeMinutes {
                    Label("Напомнить за \(formatMinutes(reminder))", systemImage: "bell")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.vertical, 6)
    }
    
    private func formatDateTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
    
    private func formatMinutes(_ value: Int) -> String {
        if value >= 60 {
            return "\(value / 60) ч"
        }
        return "\(value) мин"
    }
}

private struct AddNoteView: View {
    @ObservedObject var viewModel: NotesViewModel
    @Environment(\.dismiss) var dismiss
    let editingNote: NotesViewModel.NoteItem?
    
    @State private var title: String
    @State private var comment: String
    @State private var dueDate: Date
    @State private var reminderEnabled: Bool
    @State private var reminderBeforeMinutes: Int
    
    init(viewModel: NotesViewModel, editingNote: NotesViewModel.NoteItem? = nil) {
        self.viewModel = viewModel
        self.editingNote = editingNote
        _title = State(initialValue: editingNote?.title ?? "")
        _comment = State(initialValue: editingNote?.comment ?? "")
        _dueDate = State(initialValue: editingNote?.dueDate ?? Date())
        _reminderEnabled = State(initialValue: editingNote?.reminderBeforeMinutes != nil)
        _reminderBeforeMinutes = State(initialValue: editingNote?.reminderBeforeMinutes ?? 5)
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Название")) {
                    TextField("Введите название", text: $title)
                }
                
                Section(header: Text("Комментарий")) {
                    TextEditor(text: $comment)
                        .frame(minHeight: 100)
                }
                
                Section(header: Text("Время выполнения с датой")) {
                    DatePicker("Дата и время", selection: $dueDate)
                }
                
                Section(header: Text("Напоминание")) {
                    Toggle("Включить напоминание", isOn: $reminderEnabled)
                    if reminderEnabled {
                        Picker("За сколько", selection: $reminderBeforeMinutes) {
                            ForEach(HabitModel.reminderBeforeOptions, id: \.self) { value in
                                Text(value >= 60 ? "\(value / 60) ч" : "\(value) мин").tag(value)
                            }
                        }
                    }
                }
            }
            .navigationTitle(editingNote == nil ? "Новая заметка" : "Редактировать заметку")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Отмена") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Сохранить") {
                        if let editingNote {
                            viewModel.updateNote(
                                noteId: editingNote.id,
                                title: title,
                                comment: comment,
                                dueDate: dueDate,
                                reminderEnabled: reminderEnabled,
                                reminderBeforeMinutes: reminderEnabled ? reminderBeforeMinutes : nil
                            )
                        } else {
                            viewModel.createNote(
                                title: title,
                                comment: comment,
                                dueDate: dueDate,
                                reminderEnabled: reminderEnabled,
                                reminderBeforeMinutes: reminderEnabled ? reminderBeforeMinutes : nil
                            )
                        }
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

