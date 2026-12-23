import CoreData
#if DEBUG && targetEnvironment(simulator)
    import os
    import SidedoorData
    import SidedoorWire
#endif

/// Lets the `sidedoor` command line read and change this app's Core Data stores while the app runs.
public enum Sidedoor {
    /// Opens a container's store to the command line, in debug builds on a simulator only.
    ///
    /// - Parameters:
    ///   - container: The app's container, with its stores loaded.
    ///   - name: What the command line calls the store, or `nil` for the container's name.
    ///   - allowing: Which objects an `apply` may write: a predicate for each entity, by name, with `"*"` for
    ///     every entity that has none. `nil` allows every write, and an empty dictionary none.
    ///   - blocking: Which objects an `apply` may not write, in the same form. A block beats `allowing`.
    ///   - makeContext: Makes a new context for each write, or `nil` for the container's own background
    ///     context. Pass what the app's sync uses, so writes get the same merge policy and author.
    ///
    /// Call the function at launch, once for each container. In a release build, or on a device, the function
    /// does nothing, and a device build leaves out the code behind the function too.
    public static func open(
        _ container: NSPersistentContainer,
        as name: String? = nil,
        allowing: [String: String]? = nil,
        blocking: [String: String]? = nil,
        writingWith makeContext: (@Sendable () -> NSManagedObjectContext)? = nil
    ) {
        #if DEBUG && targetEnvironment(simulator)
            open(Store(container, as: name, allowing: allowing, blocking: blocking, writingWith: makeContext))
        #endif
    }

    /// Opens a coordinator's store to the command line, for an app that has no container to give.
    ///
    /// - Parameters:
    ///   - coordinator: The app's coordinator, with its stores added.
    ///   - name: What the command line calls the store.
    ///   - allowing: Which objects an `apply` may write: a predicate for each entity, by name, with `"*"` for
    ///     every entity that has none. `nil` allows every write, and an empty dictionary none.
    ///   - blocking: Which objects an `apply` may not write, in the same form. A block beats `allowing`.
    ///   - makeContext: Makes a new context for each write, or `nil` for a plain background context.
    ///
    /// The function does nothing in a release build or on a device, as the form that takes a container does.
    public static func open(
        _ coordinator: NSPersistentStoreCoordinator,
        as name: String,
        allowing: [String: String]? = nil,
        blocking: [String: String]? = nil,
        writingWith makeContext: (@Sendable () -> NSManagedObjectContext)? = nil
    ) {
        #if DEBUG && targetEnvironment(simulator)
            open(Store(coordinator, as: name, allowing: allowing, blocking: blocking, writingWith: makeContext))
        #endif
    }

    #if DEBUG && targetEnvironment(simulator)
        /// The app's one way in.
        private static let door = Door(
            session: Session.file(in: URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true))
        )

        /// Opens a store, logging how that went, since a launch shouldn't wait or fail for a test tool.
        ///
        /// - Parameter store: The store.
        private static func open(_ store: Store) {
            Task.detached {
                let log = Logger(subsystem: "Sidedoor", category: "server")
                do {
                    try await door.open(store)
                    log.notice("Sidedoor is open to \(store.name, privacy: .public)")
                } catch {
                    log.error("Sidedoor couldn't open \(store.name, privacy: .public): \(error, privacy: .public)")
                }
            }
        }
    #endif
}
