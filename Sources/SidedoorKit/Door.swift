#if targetEnvironment(simulator) || os(macOS)
    import Foundation
    import SidedoorData
    import SidedoorWire

    /// The app's one way in, however many stores the app opens.
    actor Door {
        /// The stores opened so far.
        private var stores = Stores()
        /// Answers the command line, once the first store is open.
        private var server: Server?
        /// Where the session file goes.
        private let file: URL

        /// Creates a door that is shut.
        ///
        /// - Parameter file: Where the session file goes.
        init(session file: URL) {
            self.file = file
        }

        /// Opens a store, starting the server when the store is the first.
        ///
        /// - Parameter store: The store.
        /// - Throws: An error when the server can't start; the next store tries again.
        func open(_ store: Store) async throws {
            stores.add(store)
            guard server == nil else { return }
            let server = try Server { await self.answer($0) }
            // Kept before the wait, during which another store may arrive and would start a second server.
            self.server = server
            do {
                try await server.start(session: file)
            } catch {
                self.server = nil
                throw error
            }
        }

        /// Answers a request from the stores open now.
        ///
        /// - Parameter request: The request.
        /// - Returns: The answer.
        private func answer(_ request: Request) async -> Reply {
            await stores.answer(request.command, in: request.store)
        }

        /// Stops answering.
        func shut() {
            server?.stop()
            server = nil
        }
    }
#endif
