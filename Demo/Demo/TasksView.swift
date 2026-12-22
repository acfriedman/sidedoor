import CoreData
import SwiftUI

/// Every task, by title, each opening its own screen.
struct TasksView: View {
    /// The tasks, kept current by Core Data.
    @FetchRequest(sortDescriptors: [SortDescriptor(\.title)], animation: .default)
    private var tasks: FetchedResults<TaskItem>

    /// The list, or a note when there is nothing in the store.
    var body: some View {
        NavigationStack {
            List(tasks) { task in
                NavigationLink(value: task) { TaskRowView(task: task) }
            }
            .overlay {
                if tasks.isEmpty {
                    ContentUnavailableView("No Tasks", systemImage: "checklist")
                }
            }
            .navigationTitle("Tasks (\(tasks.count))")
            .navigationDestination(for: TaskItem.self) { TaskView(task: $0) }
        }
    }
}

/// One task in the list.
struct TaskRowView: View {
    /// The task.
    @ObservedObject var task: TaskItem

    /// The title, struck through once done, over the name of the list the task is in.
    var body: some View {
        VStack(alignment: .leading) {
            Text(task.title ?? "").strikethrough(task.isDone)
            if let name = task.list?.name {
                Text(name).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// One task's screen, which says so when the task is deleted elsewhere.
struct TaskView: View {
    /// The task.
    @ObservedObject var task: TaskItem

    /// The task's values, or a note once the task is gone.
    var body: some View {
        if task.managedObjectContext == nil || task.isDeleted {
            ContentUnavailableView("Task Deleted", systemImage: "trash")
        } else {
            Form {
                LabeledContent("Title", value: task.title ?? "")
                LabeledContent("Done", value: task.isDone ? "Yes" : "No")
                LabeledContent("List", value: task.list?.name ?? "None")
            }
            .navigationTitle(task.title ?? "")
        }
    }
}
