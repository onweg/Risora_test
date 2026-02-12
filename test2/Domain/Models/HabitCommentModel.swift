//
//  HabitCommentModel.swift
//  test2
//

import Foundation

struct HabitCommentModel: Identifiable {
    let id: UUID
    let habitId: UUID
    let text: String
    let createdAt: Date
}
