#if targetEnvironment(simulator) || os(macOS)
    import Foundation
    import Network

    /// A connection that carries one JSON message per line, the same way in both directions.
    public struct Line: Sendable {
        /// What can go wrong on a line.
        public enum Failure: Error, Hashable {
            /// The connection couldn't be made.
            case unreachable
            /// The other side hung up before finishing a message.
            case closed
            /// A message ran past ``Line/longest`` bytes.
            case tooLong
        }

        /// The most bytes in one message, far past any real one, so a stray sender can't fill the app's memory.
        public static let longest = 64 * 1024 * 1024
        /// The byte that ends a message, which JSON text always escapes.
        private static let end = UInt8(ascii: "\n")

        /// The connection underneath.
        private let connection: NWConnection

        /// Wraps a connection that hasn't started.
        ///
        /// - Parameter connection: The connection.
        public init(_ connection: NWConnection) {
            self.connection = connection
        }

        /// Starts the connection and waits until messages can pass.
        ///
        /// - Throws: ``Failure/unreachable`` when nothing answers.
        public func open() async throws {
            let states = AsyncStream<NWConnection.State> { stream in
                connection.stateUpdateHandler = { stream.yield($0) }
            }
            connection.start(queue: .global(qos: .userInitiated))
            for await state in states {
                switch state {
                case .ready: return
                // A refused connection waits for the network to change, which at 127.0.0.1 never helps.
                case .waiting, .failed, .cancelled: throw Failure.unreachable
                default: continue
                }
            }
            throw Failure.unreachable
        }

        /// Hangs up, which also ends a ``receive(_:)`` still waiting.
        public func close() {
            connection.cancel()
        }

        /// Sends a message.
        ///
        /// - Parameter message: The message.
        /// - Throws: An error when the message can't be encoded or the connection drops.
        public func send(_ message: some Encodable) async throws {
            let data = try JSONEncoder().encode(message) + [Self.end]
            try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
                connection.send(content: data, completion: .contentProcessed { error in
                    if let error {
                        done.resume(throwing: error)
                    } else {
                        done.resume()
                    }
                })
            }
        }

        /// Waits for a message.
        ///
        /// - Parameter type: The message's type.
        /// - Returns: The message.
        /// - Throws: ``Failure``, or `DecodingError` when the line isn't such a message.
        public func receive<Message: Decodable>(_ type: Message.Type) async throws -> Message {
            var data = Data()
            while data.last != Self.end {
                guard data.count <= Self.longest else { throw Failure.tooLong }
                guard let chunk = try await chunk() else { throw Failure.closed }
                data += chunk
            }
            return try JSONDecoder().decode(type, from: data)
        }

        /// Waits for the next bytes.
        ///
        /// - Returns: The bytes, or `nil` when the other side is done sending.
        /// - Throws: An error when the connection drops.
        private func chunk() async throws -> Data? {
            try await withCheckedThrowingContinuation { done in
                connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { data, _, _, error in
                    if let error {
                        done.resume(throwing: error)
                    } else {
                        done.resume(returning: data)
                    }
                }
            }
        }
    }
#endif
