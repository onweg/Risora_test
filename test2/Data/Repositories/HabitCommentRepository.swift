//
//  HabitCommentRepository.swift
//  test2
//

import Foundation
import CoreData

private let entityName = "HabitComment"

protocol HabitCommentRepositoryProtocol {
    func getComments(habitId: UUID) -> [HabitCommentModel]
    func addComment(habitId: UUID, text: String) throws
    func deleteComment(id: UUID) throws
    /// Удалить все комментарии у привычки (чтобы подменить одним «основным» комментарием).
    func deleteComments(habitId: UUID) throws
}

class HabitCommentRepository: HabitCommentRepositoryProtocol {
    private let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
    }

    func getComments(habitId: UUID) -> [HabitCommentModel] {
        let request = NSFetchRequest<NSManagedObject>(entityName: entityName)
        request.predicate = NSPredicate(format: "habitId == %@", habitId as CVarArg)
        request.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: true)]

        do {
            let comments = try context.fetch(request)
            return comments.compactMap { comment in
                guard let id = comment.value(forKey: "id") as? UUID,
                      let text = comment.value(forKey: "text") as? String,
                      let createdAt = comment.value(forKey: "createdAt") as? Date else { return nil }
                return HabitCommentModel(id: id, habitId: habitId, text: text, createdAt: createdAt)
            }
        } catch {
            print("Error fetching comments: \(error)")
            return []
        }
    }

    func addComment(habitId: UUID, text: String) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let comment = NSEntityDescription.insertNewObject(forEntityName: entityName, into: context)
        comment.setValue(UUID(), forKey: "id")
        comment.setValue(habitId, forKey: "habitId")
        comment.setValue(trimmed, forKey: "text")
        comment.setValue(Date(), forKey: "createdAt")

        try context.save()
    }

    func deleteComment(id: UUID) throws {
        let request = NSFetchRequest<NSManagedObject>(entityName: entityName)
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)

        if let comment = try context.fetch(request).first {
            context.delete(comment)
            try context.save()
        }
    }

    func deleteComments(habitId: UUID) throws {
        let request = NSFetchRequest<NSManagedObject>(entityName: entityName)
        request.predicate = NSPredicate(format: "habitId == %@", habitId as CVarArg)
        let comments = try context.fetch(request)
        for comment in comments {
            context.delete(comment)
        }
        if !comments.isEmpty { try context.save() }
    }
}
