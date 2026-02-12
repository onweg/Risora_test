//
//  HabitCommentsViewModel.swift
//  test2
//

import Foundation
import Combine

final class HabitCommentsViewModel: ObservableObject {
    @Published var comments: [HabitCommentModel] = []
    @Published var newCommentText: String = ""
    @Published var errorMessage: String?

    let habit: HabitModel
    private let repository: HabitCommentRepositoryProtocol

    init(habit: HabitModel, repository: HabitCommentRepositoryProtocol) {
        self.habit = habit
        self.repository = repository
        loadComments()
    }

    func loadComments() {
        comments = repository.getComments(habitId: habit.id)
    }

    func addComment() {
        let text = newCommentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        do {
            try repository.addComment(habitId: habit.id, text: text)
            newCommentText = ""
            loadComments()
        } catch {
            errorMessage = "Не удалось добавить комментарий"
        }
    }

    func deleteComment(_ comment: HabitCommentModel) {
        do {
            try repository.deleteComment(id: comment.id)
            loadComments()
        } catch {
            errorMessage = "Не удалось удалить комментарий"
        }
    }
}
