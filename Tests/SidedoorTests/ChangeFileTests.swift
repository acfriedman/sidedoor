import Foundation
import SidedoorClient
import SidedoorWire
import Testing

/// Reading the JSON that `apply` takes.
struct ChangeFileTests {
    /// Each kind of change reads into its parts, and writes back to the same change.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `reads and writes every kind`() throws {
        let changes = try ChangeFile.changes(in: Data("""
        [{"insert": "Task", "as": "milk", "set": {"title": "Milk", "priority": 2}},
         {"update": "Task", "where": "isDone == NO", "set": {"isDone": true}},
         {"delete": "Task", "id": "x-coredata://A/Task/p1"}]
        """.utf8))
        #expect(changes == [
            Change(.insert, "Task", alias: "milk", values: ["title": .string("Milk"), "priority": .integer(2)]),
            Change(.update, "Task", target: .matching("isDone == NO"), values: ["isDone": .bool(true)]),
            Change(.delete, "Task", target: .id("x-coredata://A/Task/p1"))
        ])
        #expect(try ChangeFile.changes(in: JSONEncoder().encode(changes)) == changes)
    }

    /// One change needs no array around it.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `reads a lone change`() throws {
        #expect(try ChangeFile.changes(in: Data(#" {"insert": "Task"}"#.utf8)) == [Change(.insert, "Task")])
    }

    /// A change that would do something other than what was meant is refused, with the reason.
    ///
    /// - Parameters:
    ///   - json: The change.
    ///   - reason: Words the failure has to include.
    @Test(arguments: [
        (#"{"insert": "Task", "sett": {}}"#, #"unknown key "sett""#),
        (#"{"insert": "Task", "delete": "Task"}"#, "exactly one of"),
        (#"{"set": {}}"#, "exactly one of"),
        (#"{"delete": "Task"}"#, "TRUEPREDICATE"),
        (#"{"update": "Task", "where": "TRUEPREDICATE"}"#, #"needs "set""#),
        (#"{"update": "Task", "where": "a", "id": "b", "set": {"a": 1}}"#, "not both"),
        (#"{"insert": "Task", "where": "a"}"#, "an insert takes no"),
        (#"{"delete": "Task", "where": "a", "set": {"a": 1}}"#, "a delete takes no"),
        (#"{"delete": "Task", "where": "a", "as": "b"}"#, "only an insert")
    ])
    func `refuses a change that means nothing`(json: String, reason: String) {
        let failure = #expect(throws: Client.Failure.self) { try ChangeFile.changes(in: Data("[\(json)]".utf8)) }
        #expect(failure?.message.contains(reason) == true)
        #expect(failure?.message.hasPrefix("change 1") == true)
    }
}
