import CoreData
#if DEBUG && targetEnvironment(simulator)
    import os
    import SidedoorData
    import SidedoorWire
#endif

/// Lets the `sidedoor` command line read and change this app's Core Data store while the app runs.
public enum Sidedoor {
    /// Starts answering the command line, in debug builds on a simulator only.
    ///
    /// - Parameters:
    ///   - container: The app's container, with its stores loaded.
    ///   - makeContext: Makes a new context for each write, or `nil` for the container's own background
    ///     context. Pass what the app's sync uses, so writes get the same merge policy and author.
    ///
    /// Call the function once, at launch. In a release build, or on a device, the function does nothing, and a
    /// device build leaves out the code behind the function too.
    public static func open(
        _ container: NSPersistentContainer,
        writingWith makeContext: (@Sendable () -> NSManagedObjectContext)? = nil
    ) {
        #if DEBUG && targetEnvironment(simulator)
            let store = Store(container, writingWith: makeContext)
            let file = Session.file(in: URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true))
            Task.detached {
                let log = Logger(subsystem: "Sidedoor", category: "server")
                do {
                    let server = try Server(answering: store.answer)
                    try await server.start(session: file)
                    log.notice("Sidedoor is open")
                } catch {
                    log.error("Sidedoor couldn't open: \(error, privacy: .public)")
                }
            }
        #endif
    }
}
