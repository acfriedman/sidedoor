#if targetEnvironment(simulator) || os(macOS)
    import Foundation
    import Network
    import SidedoorWire

    /// Listens on this machine only and answers one request per connection.
    final class Server: Sendable {
        /// What can keep a server from starting.
        enum Failure: Error, Hashable {
            /// The system gave the listener no port.
            case noPort
        }

        /// Accepts the connections.
        private let listener: NWListener
        /// The secret each request has to carry.
        private let token: String
        /// Answers a request.
        private let answer: @Sendable (Request) async -> Reply

        /// Creates a server that isn't listening yet.
        ///
        /// - Parameter answer: Answers a request whose token has been checked.
        /// - Throws: An error when the system refuses a listener.
        init(answering answer: @escaping @Sendable (Request) async -> Reply) throws {
            let parameters = NWParameters.tcp
            // Bound to the loopback address, so nothing off this machine can connect.
            parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
            listener = try NWListener(using: parameters)
            // `SystemRandomNumberGenerator` is cryptographically secure on Apple platforms.
            token = (0 ..< 4).map { _ in String(UInt64.random(in: .min ... .max), radix: 16) }.joined()
            self.answer = answer
        }

        /// Starts listening, then says where in a session file.
        ///
        /// - Parameter file: The session file.
        /// - Throws: An error when the listener or the file fails.
        ///
        /// The listener keeps the server alive until ``stop()``.
        func start(session file: URL) async throws {
            let states = AsyncStream<NWListener.State> { stream in
                listener.stateUpdateHandler = { stream.yield($0) }
            }
            listener.newConnectionHandler = { connection in
                Task { await self.serve(Line(connection)) }
            }
            listener.start(queue: .global(qos: .userInitiated))
            for await state in states {
                switch state {
                case .ready:
                    guard let port = listener.port?.rawValue else { throw Failure.noPort }
                    return try Session(port: port, token: token).write(to: file)
                case let .failed(error), let .waiting(error): throw error
                default: continue
                }
            }
        }

        /// Answers the one request a connection brings, then hangs up.
        ///
        /// - Parameter line: The connection.
        private func serve(_ line: Line) async {
            defer { line.close() }
            do {
                try await line.open()
                let request = try await line.receive(Request.self)
                guard request.token == token else {
                    return try await line
                        .send(Reply.refused("the token isn't this launch's; read the session file again"))
                }
                guard request.expires > Date() else {
                    return try await line.send(Reply.refused("the request expired before the app read the request"))
                }
                try await line.send(answer(request))
            } catch let error as DecodingError {
                // Most likely a command line newer or older than the package in the app.
                try? await line.send(Reply.refused("the app couldn't read the request: \(error)"))
            } catch {
                // The other side hung up, so there is nobody to tell.
            }
        }

        /// Stops listening.
        func stop() {
            listener.cancel()
        }
    }
#endif
