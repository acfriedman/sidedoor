import Foundation
import Network
import SidedoorWire

/// Asks a running app to read or change its store.
public struct Client: Sendable {
    /// Why an app couldn't be asked, worded for whoever typed the command.
    public struct Failure: Error, Hashable {
        /// The reason, and what to do about it.
        public var message: String

        /// Creates a failure.
        ///
        /// - Parameter message: The reason, and what to do about it.
        public init(message: String) {
            self.message = message
        }
    }

    /// How to reach the app.
    let session: Session
    /// How many seconds to wait for an answer.
    let patience: TimeInterval

    /// Reads how to reach an app from the app's session file.
    ///
    /// - Parameters:
    ///   - file: The session file.
    ///   - patience: How many seconds to wait for an answer.
    /// - Throws: ``Failure`` when the app never wrote one.
    public init(session file: URL, patience: TimeInterval = 10) throws {
        do {
            session = try Session(contentsOf: file)
        } catch {
            throw Failure(message: """
            the app has no Sidedoor session at \(file.path)
            Launch a debug build that calls `Sidedoor.open(container)`.
            """)
        }
        self.patience = patience
    }

    /// Sends a command and waits for the answer.
    ///
    /// - Parameters:
    ///   - command: The command.
    ///   - store: The name of the store to use, or `nil` to let the entities decide.
    /// - Returns: The answer, which may be a refusal.
    /// - Throws: ``Failure`` when the app isn't running or doesn't answer in time.
    public func ask(_ command: Command, in store: String? = nil) async throws -> Reply {
        guard let port = NWEndpoint.Port(rawValue: session.port) else {
            throw Failure(message: "the session file names no port")
        }
        let line = Line(NWConnection(host: "127.0.0.1", port: port, using: .tcp))
        let expires = Date(timeIntervalSinceNow: patience)
        // Hanging up ends whichever wait is under way, which is how the deadline reaches a stuck app.
        let deadline = Task {
            try await Task.sleep(for: .seconds(patience))
            line.close()
        }
        defer {
            deadline.cancel()
            line.close()
        }
        do {
            try await line.open()
        } catch {
            throw Failure(message: "the app isn't running; launch the app and try again")
        }
        do {
            try await line.send(Request(token: session.token, command: command, store: store, expires: expires))
            return try await line.receive(Reply.self)
        } catch let error as DecodingError {
            throw Failure(
                message: "the app's answer couldn't be read, so its SidedoorKit may be another version: \(error)"
            )
        } catch {
            throw Failure(message: """
            the app closed the connection or didn't answer within \(patience.formatted()) seconds
            The app may have crashed, stopped at a breakpoint, or gone to the background. \
            If the command was an apply, fetch before trying again, since the save may have gone through.
            """)
        }
    }
}
