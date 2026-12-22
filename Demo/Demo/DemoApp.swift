import CoreData
import SidedoorKit
import SwiftUI

/// A to-do app with no way to add a task, so everything on screen comes in through Sidedoor.
@main
struct DemoApp: App {
    /// The app's store.
    private let container: NSPersistentContainer

    /// Loads the store and opens Sidedoor on the store.
    init() {
        container = NSPersistentContainer(name: "Demo")
        container.loadPersistentStores { _, error in
            if let error {
                fatalError("The demo's store didn't load: \(error)")
            }
        }
        container.viewContext.automaticallyMergesChangesFromParent = true
        #if DEBUG
            Sidedoor.open(container)
        #endif
    }

    /// The app's one window.
    var body: some Scene {
        WindowGroup {
            TasksView().environment(\.managedObjectContext, container.viewContext)
        }
    }
}
