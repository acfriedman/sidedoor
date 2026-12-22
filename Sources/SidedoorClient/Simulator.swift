import Foundation

#if os(macOS)
    /// Finds an app's files on a simulator.
    public enum Simulator {
        /// The app's data container, whose path changes with each fresh install.
        ///
        /// - Parameters:
        ///   - app: The app's bundle identifier.
        ///   - device: The simulator's name or UDID, or `booted`.
        /// - Returns: The container's folder on this Mac.
        /// - Throws: ``Client/Failure`` with what `simctl` said.
        public static func container(of app: String, on device: String) throws -> URL {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
            process.arguments = ["simctl", "get_app_container", device, app, "data"]
            let output = Pipe()
            let errors = Pipe()
            process.standardOutput = output
            process.standardError = errors
            try process.run()
            let path = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            let complaint = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw Client.Failure(message: """
                simctl found no \(app) on \(device); is the simulator booted and the app installed?
                \(complaint.trimmingCharacters(in: .whitespacesAndNewlines))
                """)
            }
            return URL(fileURLWithPath: path.trimmingCharacters(in: .whitespacesAndNewlines), isDirectory: true)
        }
    }
#endif
