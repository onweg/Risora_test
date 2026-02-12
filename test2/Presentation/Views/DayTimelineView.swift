//
//  DayTimelineView.swift
//  test2
//

import SwiftUI

private enum ListPage: Int, CaseIterable, Hashable {
    case habits = 0
    case tasks = 1
    var title: String { self == .habits ? "Привычки" : "Задачи" }
}

/// Под календарём — список привычек и задач; свайп влево/вправо переключает «Привычки» ↔ «Задачи».
struct DayTimelineView: View {
    let date: Date
    let dayLabel: String
    let items: [(habit: HabitModel, isCompleted: Bool, completionCount: Int, weeklyCompletionCount: Int, canEdit: Bool, weeklyCompletionDates: [Date])]
    let themeName: (UUID?) -> String?
    let themeColor: (UUID?) -> Color?
    var commentForHabit: (UUID) -> String? = { _ in nil }
    let onToggle: (UUID, Date) -> Void
    var onEditHabit: (HabitModel) -> Void = { _ in }
    var onDeleteHabit: (UUID, String) -> Void = { _, _ in }

    @State private var selectedPage: ListPage = .habits

    private var habits: [(habit: HabitModel, isCompleted: Bool, completionCount: Int, weeklyCompletionCount: Int, canEdit: Bool, weeklyCompletionDates: [Date])] {
        items.filter { !$0.habit.isTask }
    }

    private var tasks: [(habit: HabitModel, isCompleted: Bool, completionCount: Int, weeklyCompletionCount: Int, canEdit: Bool, weeklyCompletionDates: [Date])] {
        items.filter { $0.habit.isTask }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(dayLabel)
                .font(.headline)
                .foregroundColor(.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)

            // Переключатель: Привычки | Задачи (тап или свайп)
            HStack(spacing: 0) {
                ForEach([ListPage.habits, ListPage.tasks], id: \.rawValue) { page in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) { selectedPage = page }
                    } label: {
                        Text(page.title)
                            .font(.subheadline.weight(selectedPage == page ? .semibold : .regular))
                            .foregroundColor(selectedPage == page ? .primary : .secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(Color(uiColor: .secondarySystemGroupedBackground))
            .cornerRadius(8)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            TabView(selection: $selectedPage) {
                listPage(items: habits)
                    .tag(ListPage.habits)
                listPage(items: tasks)
                    .tag(ListPage.tasks)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private func listPage(
        items: [(habit: HabitModel, isCompleted: Bool, completionCount: Int, weeklyCompletionCount: Int, canEdit: Bool, weeklyCompletionDates: [Date])]
    ) -> some View {
        ScrollView(.vertical, showsIndicators: true) {
            sectionContent(items: items)
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
        }
    }

    private func sectionContent(
        items: [(habit: HabitModel, isCompleted: Bool, completionCount: Int, weeklyCompletionCount: Int, canEdit: Bool, weeklyCompletionDates: [Date])]
    ) -> some View {
        Group {
            if items.isEmpty {
                Text("Нет запланировано")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(items, id: \.habit.id) { item in
                        DayListItemRow(
                            habit: item.habit,
                            isCompleted: item.isCompleted,
                            themeName: themeName(item.habit.themeId),
                            themeColor: themeColor(item.habit.themeId),
                            isTask: item.habit.isTask,
                            commentPreview: commentForHabit(item.habit.id),
                            onTap: { onToggle(item.habit.id, date) },
                            onEdit: { onEditHabit(item.habit) },
                            onDelete: { onDeleteHabit(item.habit.id, item.habit.name) }
                        )
                    }
                }
            }
        }
    }

}

/// Одна строка в списке дня: галочка, название, время «с — до», тема/комментарий.
private struct DayListItemRow: View {
    let habit: HabitModel
    let isCompleted: Bool
    let themeName: String?
    let themeColor: Color?
    let isTask: Bool
    var commentPreview: String? = nil
    let onTap: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    /// Первая строка комментария (остальное обрезаем для слота).
    private var commentFirstLine: String? {
        guard let c = commentPreview, !c.isEmpty else { return nil }
        let first = c.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return first?.isEmpty == false ? first : nil
    }

    private var subtitle: String {
        var parts: [String] = []
        if let time = habit.allowedTimeWindowString { parts.append(time) }
        if let travel = habit.travelTimeString { parts.append(travel) }
        if let t = themeName, !t.isEmpty { parts.append(t) }
        if let c = commentFirstLine { parts.append(c) }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            // Кружок слева: тап = отметить выполненным / снять
            Button(action: onTap) {
                Image(systemName: isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundColor(isCompleted ? .green : .secondary)
            }
            .buttonStyle(.plain)

            // Вся область справа от кружка: тап по всему квадратику = открыть редактирование
            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(habit.name)
                        .font(.body.weight(.medium))
                        .foregroundColor(.primary)
                        .multilineTextAlignment(.leading)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .background(backgroundColor)
        .cornerRadius(10)
        .contextMenu {
            Button {
                onEdit()
            } label: {
                Label("Редактировать", systemImage: "pencil")
            }
            Button(role: .destructive) {
                onDelete()
            } label: {
                Label("Удалить", systemImage: "trash")
            }
        }
    }

    private var backgroundColor: Color {
        if let color = themeColor {
            return color.opacity(0.2)
        }
        return isTask ? Color(red: 0.0, green: 0.35, blue: 0.2).opacity(0.2) : Color.blue.opacity(0.12)
    }
}
