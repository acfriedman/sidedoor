import SidedoorData
import SidedoorWire
import Testing

/// Reading a store and its model.
struct FetchTests {
    /// Three tasks, two of them in a list.
    private static let tasks = """
    [{"insert": "List", "as": "food", "set": {"name": "Groceries"}},
     {"insert": "Task", "set": {"title": "Milk", "priority": 1, "list": {"ref": "food"}}},
     {"insert": "Task", "set": {"title": "Eggs", "priority": 3, "list": {"ref": "food"}}},
     {"insert": "Task", "set": {"title": "Call", "priority": 2}}]
    """

    /// The overview counts each entity, and an abstract one counts its subentities' objects.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `overview counts objects`() async throws {
        let fixture = try Fixture()
        try await fixture.apply(Self.tasks)
        guard case let .overview(stores) = await fixture.store.answer(.overview), let overview = stores.first else {
            Issue.record("no overview")
            return
        }
        #expect(overview.entities == [
            .init(name: "Item", count: 3),
            .init(name: "List", count: 1),
            .init(name: "Task", count: 3)
        ])
        #expect(overview.name == "Fixture")
        #expect(overview.viewContextMergesSaves == false)
    }

    /// An entity's description covers types, defaults, and both ends of a relationship.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `describes an entity`() async throws {
        guard case let .entity(task) = try await Fixture().store.answer(.describe(entity: "Task")) else {
            Issue.record("no entity")
            return
        }
        #expect(task.attributes.contains(
            .init(name: "isDone", type: "boolean", isOptional: true, defaultValue: .bool(false))
        ))
        #expect(task.attributes.contains(.init(name: "note", type: "string", isOptional: true, defaultValue: nil)))
        #expect(task.relationships == [
            .init(name: "list", destination: "List", isToMany: false, isOptional: true, inverse: "tasks")
        ])
    }

    /// The limit cuts the objects but not the total.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `filters, sorts and limits`() async throws {
        let fixture = try Fixture()
        try await fixture.apply(Self.tasks)
        let page = try await fixture.fetch(Query("Task", predicate: "priority > 1", sort: "-priority", limit: 1))
        #expect(page.total == 2)
        #expect(page.objects.map { $0.attributes["title"] } == [.string("Eggs")])
    }

    /// A relationship prints as IDs that a later fetch or change can use.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `prints relationships as IDs`() async throws {
        let fixture = try Fixture()
        let ids = try await fixture.apply(Self.tasks).flatMap(\.ids)
        let list = try #require(try await fixture.fetch(Query("List")).objects.first)
        #expect(list.relationships["tasks"] == .object([
            "count": .integer(2),
            "ids": .array([.string(ids[1]), .string(ids[2])])
        ]))
        let task = try await fixture.fetch(Query("Task", predicate: "title == 'Milk'")).objects.first
        #expect(task?.relationships["list"] == .string(list.id))
    }

    /// Input that makes Core Data raise an exception comes back as a refusal, and the process lives on.
    ///
    /// - Parameters:
    ///   - query: The query.
    ///   - reason: Words the refusal has to include.
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test(arguments: [
        (Query("Task", predicate: "title =="), "didn't parse"),
        (Query("Task", predicate: "title == %@"), "didn't parse"),
        (Query("Task", predicate: "titel == 'Milk'"), "titel"),
        (Query("Task", sort: "titel"), "titel"),
        (Query("Tusk"), "the entities are Item, List, Task"),
        (Query("Task", limit: 0), "1 or more")
    ])
    func `refuses a bad query`(query: Query, reason: String) async throws {
        guard case let .refused(message) = try await Fixture().store.answer(.fetch(query)) else {
            Issue.record("not refused")
            return
        }
        #expect(message.contains(reason), "\(message)")
    }
}
