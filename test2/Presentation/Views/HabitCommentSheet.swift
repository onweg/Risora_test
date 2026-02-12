//
//  HabitCommentSheet.swift
//  test2
//

import SwiftUI

/// Окно для просмотра и редактирования комментария к привычке/задаче.
struct HabitCommentSheet: View {
    let habit: HabitModel
    /// Начальный текст комментария (например из HabitCommentRepository).
    var initialComment: String? = nil
    let onSave: (String?) -> Void

    @State private var commentText: String = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 12) {
                Text(habit.name)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                TextEditor(text: $commentText)
                    .font(.body)
                    .frame(minHeight: 120)
                    .padding(8)
                    .background(Color(uiColor: .secondarySystemGroupedBackground))
                    .cornerRadius(10)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                    )
                Spacer()
            }
            .padding()
            .navigationTitle("Комментарий")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        let value = commentText.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(value.isEmpty ? nil : value)
                        dismiss()
                    }
                }
            }
            .onAppear {
                commentText = initialComment ?? ""
            }
        }
    }
}
