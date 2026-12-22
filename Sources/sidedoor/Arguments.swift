import Foundation
import SidedoorClient
import SidedoorWire

/// What the command line was asked to do, and to which app.
struct Arguments {
    /// The bundle identifier of the app.
    var app: String?
    /// The simulator's name or UDID.
    var device: String
    /// A session file to use in place of a simulator app's own.
    var session: String?
    /// The name of the store to use.
    var store: String?
    /// The most objects to fetch.
    var limit = 20
    /// The filter for a fetch.
    var predicate: String?
    /// The key path to sort a fetch by.
    var sort: String?
    /// The words that aren't options: the command and what it acts on.
    var words: [String] = []

    /// Reads the arguments, taking the app and device from the environment when no option names them.
    ///
    /// - Parameters:
    ///   - arguments: The arguments after the program's name.
    ///   - environment: The environment.
    /// - Throws: ``Client/Failure`` for an unknown option or one missing its value.
    init(_ arguments: [String], environment: [String: String]) throws {
        app = environment["SIDEDOOR_APP"]
        device = environment["SIDEDOOR_DEVICE"] ?? "booted"
        var rest = arguments[...]
        while let word = rest.popFirst() {
            guard word.hasPrefix("--") else {
                words.append(word)
                continue
            }
            guard let value = rest.popFirst() else { throw Client.Failure(message: "\(word) needs a value") }
            switch word {
            case "--app": app = value
            case "--device": device = value
            case "--session": session = value
            case "--store": store = value
            case "--where": predicate = value
            case "--sort": sort = value
            case "--limit":
                guard let number = Int(value) else {
                    throw Client.Failure(message: "--limit takes a number, not \(value)")
                }
                limit = number
            default: throw Client.Failure(message: "unknown option \(word); run `sidedoor help`")
            }
        }
    }

    /// The command to send.
    ///
    /// - Returns: The command.
    /// - Throws: ``Client/Failure`` when the words make no command or the changes can't be read.
    func command() throws -> Command {
        switch (words.first, words.count) {
        case ("describe", 1): return .overview
        case ("describe", 2): return .describe(entity: words[1])
        case ("fetch", 2): return .fetch(Query(words[1], predicate: predicate, sort: sort, limit: limit))
        case ("apply", 2): return try .apply(ChangeFile.changes(in: changes(words[1])))
        default: throw Client.Failure(message: "\(words.joined(separator: " ")) isn't a command; run `sidedoor help`")
        }
    }

    /// Reads the JSON an `apply` names.
    ///
    /// - Parameter source: The JSON itself, a file's path, or `-` for standard input.
    /// - Returns: The JSON.
    /// - Throws: ``Client/Failure`` when there is no such file.
    private func changes(_ source: String) throws -> Data {
        if source == "-" {
            return FileHandle.standardInput.readDataToEndOfFile()
        }
        if source.hasPrefix("{") || source.hasPrefix("[") {
            return Data(source.utf8)
        }
        guard let data = FileManager.default.contents(atPath: source) else {
            throw Client.Failure(message: "there is no file \(source)")
        }
        return data
    }

    /// The session file of the app to ask.
    ///
    /// - Returns: The file.
    /// - Throws: ``Client/Failure`` when no app is named or the simulator doesn't have the app.
    func sessionFile() throws -> URL {
        if let session {
            return URL(fileURLWithPath: session)
        }
        guard let app else {
            throw Client.Failure(message: "name the app with --app <bundle id>, or set SIDEDOOR_APP")
        }
        return try Session.file(in: Simulator.container(of: app, on: device))
    }
}
