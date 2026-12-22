import Foundation
import SidedoorClient
import SidedoorWire

/// The version `--version` prints.
let version = "0.1.0"

/// What `sidedoor` with no arguments, or `help`, prints.
let usage = """
usage: sidedoor <command> [options]

Reads and changes the Core Data store of an app running on a simulator, while the app runs.

  describe                List each store with its entities, their object counts, and its files.
  describe <Entity>       Show an entity's attributes and relationships.
  fetch <Entity>          Print objects. Narrow with --where, --sort and --limit.
  apply <json|file|->     Insert, update and delete objects, saved together or not at all.

  --app <bundle id>       The app; or set SIDEDOOR_APP.
  --device <name|udid>    The simulator, `booted` unless given; or set SIDEDOOR_DEVICE.
  --session <file>        Use this session file instead of looking up a simulator app's.
  --store <name>          The store, needed only when several have the entity.
  --where <predicate>     An NSPredicate, such as 'isDone == NO AND title CONTAINS "milk"'.
  --sort <key>            The key to sort by; -key for descending.
  --limit <count>         The most objects to print, 20 unless given.

A change is an object whose first key says what to do. Later changes can refer to an inserted object
by the name "as" gives it. A reference is {"ref": name}, {"id": id} or {"where": predicate}.

  [{"insert": "List", "as": "food", "set": {"name": "Groceries"}},
   {"insert": "Task", "set": {"title": "Milk", "list": {"ref": "food"}}},
   {"update": "Task", "where": "title == 'Eggs'", "set": {"isDone": true, "dueAt": "2026-01-31T09:00:00Z"}},
   {"delete": "Task", "where": "isDone == YES"}]

Answers are JSON on standard output. A refusal prints why on standard error, exits 1, and saves nothing.
"""

/// Writes a line to standard error, where messages that aren't the command's output go.
///
/// - Parameter text: The line.
func complain(_ text: String) {
    FileHandle.standardError.write(Data((text + "\n").utf8))
}

/// Prints an answer as JSON.
///
/// - Parameter answer: The answer.
/// - Throws: An error when the answer can't be encoded.
func show(_ answer: some Encodable) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    try print(String(decoding: encoder.encode(answer), as: UTF8.self))
}

/// Runs a command.
///
/// - Parameter arguments: The arguments after the program's name.
/// - Returns: The exit status: 0 when the app did what was asked, 1 otherwise.
func run(_ arguments: [String]) async -> Int32 {
    do {
        let arguments = try Arguments(arguments, environment: ProcessInfo.processInfo.environment)
        // The command is read first, so a mistake in the changes shows without a simulator running.
        let command = try arguments.command()
        switch try await Client(session: arguments.sessionFile()).ask(command, in: arguments.store) {
        case let .overview(stores): try show(stores)
        case let .entity(entity): try show(entity)
        case let .page(page): try show(page)
        case let .applied(applied): try show(applied)
        case let .refused(reason):
            complain("sidedoor: \(reason)")
            return 1
        }
        return 0
    } catch let failure as Client.Failure {
        complain("sidedoor: \(failure.message)")
    } catch {
        complain("sidedoor: \(error)")
    }
    return 1
}

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case nil, "help", "--help", "-h": print(usage)
case "--version": print(version)
default: await exit(run(arguments))
}
