#if targetEnvironment(simulator) || os(macOS)
    import Foundation

    /// How to reach a running app: a file the app writes in its own container for the command line to read.
    public struct Session: Codable, Hashable, Sendable {
        /// The port the app listens on, at 127.0.0.1.
        public var port: UInt16
        /// The secret each request has to carry, new for every launch.
        public var token: String

        /// Creates a session.
        ///
        /// - Parameters:
        ///   - port: The port the app listens on.
        ///   - token: The secret each request has to carry.
        public init(port: UInt16, token: String) {
            self.port = port
            self.token = token
        }

        /// Where the session file goes in an app's data container.
        ///
        /// - Parameter container: The data container, which is the app's home folder.
        /// - Returns: The file.
        public static func file(in container: URL) -> URL {
            container.appendingPathComponent("Library/Caches/Sidedoor/session.json")
        }

        /// Reads a session file.
        ///
        /// - Parameter file: The file.
        /// - Throws: An error when the file is missing or isn't a session.
        public init(contentsOf file: URL) throws {
            self = try JSONDecoder().decode(Session.self, from: Data(contentsOf: file))
        }

        /// Writes the session where only the current user can read the token.
        ///
        /// - Parameter file: The file, whose folder is created when missing.
        /// - Throws: An error when the file can't be written.
        public func write(to file: URL) throws {
            let folder = file.deletingLastPathComponent()
            let files = FileManager.default
            try files.createDirectory(
                at: folder,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
            try JSONEncoder().encode(self).write(to: file, options: .atomic)
            try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        }
    }
#endif
