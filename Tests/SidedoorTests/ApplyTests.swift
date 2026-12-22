import CoreData
import SidedoorData
import SidedoorWire
import Testing

/// Changing a store.
struct ApplyTests {
    /// Every attribute type takes the same JSON a fetch prints.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `values survive a round trip`() async throws {
        let fixture = try Fixture()
        try await fixture.apply("""
        [{"insert": "Task", "set": {
          "title": "Milk", "isDone": true, "dueAt": "2026-01-31T09:00:00Z", "priority": -7, "cost": "12.50",
          "weight": 2, "key": "8E1B4F5C-2C7B-4C5E-9E0A-0F7D3C1B2A69", "photo": "aGk="}}]
        """)
        let task = try #require(try await fixture.fetch(Query("Task")).objects.first)
        #expect(task.attributes == [
            "title": .string("Milk"),
            "isDone": .bool(true),
            "dueAt": .string("2026-01-31T09:00:00.000Z"),
            "priority": .integer(-7),
            "cost": .string("12.5"),
            "weight": .number(2),
            "key": .string("8E1B4F5C-2C7B-4C5E-9E0A-0F7D3C1B2A69"),
            "photo": .string("aGk="),
            "note": .null
        ])
        let printed = Change(.insert, "Task", values: task.attributes)
        guard case .applied = await fixture.store.answer(.apply([printed])) else {
            Issue.record("a fetched object can't be inserted")
            return
        }
    }

    /// An update and a delete reach every match, and report the objects by ID.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `updates and deletes matches`() async throws {
        let fixture = try Fixture()
        let ids = try await fixture.apply("""
        [{"insert": "Task", "set": {"title": "Milk"}}, {"insert": "Task", "set": {"title": "Eggs"}}]
        """).flatMap(\.ids)
        let applied = try await fixture.apply("""
        [{"update": "Task", "where": "isDone == NO", "set": {"isDone": true}}, {"delete": "Task", "id": "\(ids[0])"}]
        """)
        #expect(Set(applied[0].ids) == Set(ids))
        #expect(applied[1].ids == [ids[0]])
        #expect(try await fixture.fetch(Query("Task", predicate: "isDone == YES")).objects.map(\.id) == [ids[1]])
    }

    /// A reference can name an object inserted earlier in the same apply, saved or not.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `relationships take references`() async throws {
        let fixture = try Fixture()
        try await fixture.apply("""
        [{"insert": "Task", "as": "b", "set": {"title": "B"}},
         {"insert": "Task", "set": {"title": "A"}},
         {"insert": "List", "set": {"name": "L", "tasks": [{"ref": "b"}, {"where": "title == 'A'"}]}}]
        """)
        #expect(try await fixture.fetch(Query("Task", predicate: "list.name == 'L'")).total == 2)
        try await fixture.apply(#"[{"update": "Task", "where": "title == 'A'", "set": {"list": null}}]"#)
        #expect(try await fixture.fetch(Query("Task", predicate: "list.name == 'L'")).total == 1)
    }

    /// One bad change stops the whole apply, with a reason that says which change and why.
    ///
    /// - Parameters:
    ///   - json: The bad change, applied after a good one.
    ///   - reason: Words the refusal has to include.
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test(arguments: [
        (#"{"insert": "Task", "set": {}}"#, "Task.title"),
        (#"{"insert": "Task", "set": {"titel": "x"}}"#, "Task has no titel"),
        (#"{"insert": "Task", "set": {"title": 5}}"#, "Task.title takes a string, not 5"),
        (#"{"insert": "Task", "set": {"title": "x", "priority": 40000}}"#, "16-bit"),
        (#"{"insert": "Task", "set": {"title": "x", "isDone": 1}}"#, "true or false"),
        (#"{"insert": "Task", "set": {"title": "x", "dueAt": "tomorrow"}}"#, "a date such as"),
        (#"{"insert": "Task", "set": {"title": "x", "cost": "12 dollars"}}"#, "a number"),
        (#"{"insert": "Task", "set": {"title": "x", "list": {"ref": "nope"}}}"#, "no earlier insert"),
        (#"{"insert": "Task", "set": {"title": "x", "list": {"where": "TRUEPREDICATE"}}}"#, "matches 0 List"),
        (#"{"insert": "Task", "set": {"title": "x", "list": {"ref": "ok"}}}"#, "is a Task, not a List"),
        (#"{"insert": "Task", "as": "ok", "set": {"title": "x"}}"#, "already used"),
        (#"{"insert": "Item"}"#, "insert one of Task"),
        (#"{"update": "Task", "where": "title == 'none'", "set": {"title": "x"}}"#, "no Task matches"),
        (#"{"delete": "Task", "where": "titel == 1"}"#, "titel"),
        (#"{"delete": "Task", "id": "nonsense"}"#, "isn't an ID")
    ])
    func `a bad change saves nothing`(json: String, reason: String) async throws {
        let fixture = try Fixture()
        let message = try await fixture.refusal(#"[{"insert": "Task", "as": "ok", "set": {"title": "ok"}}, \#(json)]"#)
        #expect(message.contains(reason), "\(message)")
        #expect(try await fixture.fetch(Query("Task")).total == 0)
    }

    /// By the time an apply answers, a view context that merges saves has the change.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test @MainActor func `the view context has merged when apply answers`() async throws {
        let fixture = try Fixture()
        let view = fixture.container.viewContext
        view.automaticallyMergesChangesFromParent = true
        try await fixture.apply(#"[{"insert": "Task", "set": {"title": "Milk"}}]"#)
        let task = try #require(try view.fetch(NSFetchRequest<NSManagedObject>(entityName: "Task")).first)
        #expect(task.value(forKey: "title") as? String == "Milk")

        try await fixture.apply(#"[{"update": "Task", "where": "TRUEPREDICATE", "set": {"title": "Oat milk"}}]"#)
        #expect(task.value(forKey: "title") as? String == "Oat milk")
        try await fixture.apply(#"[{"delete": "Task", "where": "TRUEPREDICATE"}]"#)
        #expect(task.isDeleted || task.managedObjectContext == nil)
    }

    /// Writes use the context the app provides, and leave a context with unsaved work alone.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `writes with the app's own context`() async throws {
        let container = try Fixture().container
        let shared = container.newBackgroundContext()
        let store = Store(container, writingWith: { shared })
        await shared.perform {
            _ = NSEntityDescription.insertNewObject(forEntityName: "List", into: shared)
        }
        guard case let .refused(reason) = await store.answer(.apply([Change(.insert, "Task")])) else {
            Issue.record("not refused")
            return
        }
        #expect(reason.contains("unsaved changes"))
        #expect(await shared.perform { shared.hasChanges })
    }
}
