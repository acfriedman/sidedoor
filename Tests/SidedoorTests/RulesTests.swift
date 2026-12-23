import CoreData
import SidedoorData
import SidedoorWire
import Testing

/// Limiting which objects an apply may write.
struct RulesTests {
    /// The rules most tests use: accounts of team 7, and those accounts' notes.
    private static let team = ["Account": "team == 7", "Note": "account.team == 7"]

    /// Writes inside the rules go through, a note that only links to an account included.
    ///
    /// - Throws: An error when a store fails, which fails the test.
    @Test func `writes what the rules allow`() async throws {
        let bank = try await Bank()
        let store = Store(bank.container, allowing: Self.team)
        #expect(await store.refusal("""
        [{"insert": "Account", "as": "new", "set": {"number": 3, "team": 7}},
         {"insert": "Note", "set": {"text": "new", "account": {"ref": "new"}}},
         {"update": "Note", "where": "text == 'ours'", "set": {"text": "changed"}},
         {"delete": "Account", "where": "number == 1"}]
        """) == nil)
        // The deleted account took the changed note along.
        #expect(try await bank.contents() == ["2 of 9", "3 of 7", "new in 3", "theirs in 2"])

        // The link is the note's to keep, so an account needs no rule for a note to join.
        let notes = Store(bank.container, allowing: ["Note": "text BEGINSWITH 'new'"])
        #expect(await notes.refusal("""
        [{"insert": "Note", "set": {"text": "newer", "account": {"where": "number == 2"}}}]
        """) == nil)
    }

    /// Nothing outside the rules is written, whether a change names the object or reaches the object sideways.
    ///
    /// - Parameters:
    ///   - json: The changes.
    ///   - reason: Words the refusal has to include.
    /// - Throws: An error when a store fails, which fails the test.
    @Test(arguments: [
        (#"[{"update": "Account", "where": "number == 2", "set": {"number": 5}}]"#, "rule for Account leaves out"),
        (#"[{"delete": "Account", "where": "number == 2"}]"#, "would delete Account"),
        (#"[{"update": "Account", "where": "TRUEPREDICATE", "set": {"number": 5}}]"#, "rule for Account leaves out"),
        (#"[{"insert": "Account", "set": {"number": 5, "team": 9}}]"#, "would leave a new Account outside"),
        // Changing an object to fit the rule first, to write or delete the object next.
        (#"[{"update": "Account", "where": "number == 2", "set": {"team": 7}}]"#, "rule for Account leaves out"),
        ("""
        [{"update": "Account", "where": "number == 2", "set": {"team": 7}},
         {"delete": "Account", "where": "number == 2"}]
        """, "would delete Account"),
        // Taking another account's note, by the note and by the account.
        (#"[{"update": "Note", "where": "text == 'theirs'", "set": {"account": {"where": "number == 1"}}}]"#, "Note"),
        (
            #"[{"update": "Account", "where": "number == 1", "set": {"notes": [{"where": "text == 'theirs'"}]}}]"#,
            "Note"
        ),
        // Moving an object out of the rule's reach.
        (#"[{"update": "Account", "where": "number == 1", "set": {"team": 9}}]"#, "would leave Account"),
        (#"[{"update": "Note", "where": "text == 'ours'", "set": {"account": null}}]"#, "would leave Note"),
        // An entity without a rule.
        (#"[{"insert": "Log", "set": {"text": "x"}}]"#, "no rule in the app allows writing Log"),
        // One change of two is outside.
        ("""
        [{"update": "Account", "where": "number == 1", "set": {"number": 6}}, {"insert": "Log"}]
        """, "no rule in the app allows writing Log")
    ])
    func `refuses what the rules leave out`(json: String, reason: String) async throws {
        let bank = try await Bank()
        let before = try await bank.contents()
        let refusal = try #require(await Store(bank.container, allowing: Self.team).refusal(json))
        #expect(refusal.contains(reason), "\(refusal)")
        #expect(try await bank.contents() == before)
    }

    /// Deleting an allowed object doesn't delete others along with the object, even in a context that leaves
    /// cascading to the save.
    ///
    /// - Parameter late: Whether the app's context cascades only on saving.
    /// - Throws: An error when a store fails, which fails the test.
    @Test(arguments: [false, true])
    func `a cascade stays inside the rules`(late: Bool) async throws {
        let bank = try await Bank()
        let context = bank.container.newBackgroundContext()
        context.propagatesDeletesAtEndOfEvent = !late
        let store = Store(bank.container, allowing: ["Account": "team == 7"], writingWith: { context })
        let refusal = try #require(await store.refusal(#"[{"delete": "Account", "where": "number == 1"}]"#))
        #expect(refusal.contains("would delete Note"), "\(refusal)")
        #expect(try await bank.contents().count == 4)
        #expect(context.propagatesDeletesAtEndOfEvent == !late)
    }

    /// An insert can't overwrite another object through a unique value and the app's merge policy.
    ///
    /// - Throws: An error when a store fails, which fails the test.
    @Test func `a merge policy can't reach past the rules`() async throws {
        let bank = try await Bank()
        let context = bank.container.newBackgroundContext()
        context.mergePolicy = NSMergePolicy.mergeByPropertyObjectTrump
        let changes = #"[{"insert": "Account", "set": {"number": 2, "team": 7}}]"#
        let store = Store(bank.container, allowing: Self.team, writingWith: { context })
        let refusal = try #require(await store.refusal(changes))
        #expect(refusal.contains("another Account already has number 2"), "\(refusal)")
        #expect(try await bank.contents().contains("2 of 9"))
        #expect(context.mergePolicy as? NSMergePolicy == .mergeByPropertyObjectTrump)

        // Without rules, the app's policy still decides, and overwrites.
        #expect(await Store(bank.container, writingWith: { context }).refusal(changes) == nil)
        #expect(try await bank.contents().contains("2 of 7"))
    }

    /// Reordering an ordered relationship writes the object that holds the order.
    ///
    /// - Throws: An error when a store fails, which fails the test.
    @Test func `an order belongs to its owner`() async throws {
        let fixture = try Fixture()
        try await fixture.apply("""
        [{"insert": "Task", "as": "a", "set": {"title": "A"}}, {"insert": "Task", "as": "b", "set": {"title": "B"}},
         {"insert": "List", "set": {"name": "L", "tasks": [{"ref": "a"}, {"ref": "b"}]}}]
        """)
        let store = Store(fixture.container, allowing: ["Task": "TRUEPREDICATE"])
        let refusal = try #require(await store.refusal("""
        [{"update": "List", "where": "name == 'L'",
          "set": {"tasks": [{"where": "title == 'B'"}, {"where": "title == 'A'"}]}}]
        """))
        #expect(refusal.contains("no rule in the app allows writing List"), "\(refusal)")
    }

    /// A rule covers subentities, unless a subentity has a rule of its own.
    ///
    /// - Throws: An error when a store fails, which fails the test.
    @Test func `the nearest rule decides`() async throws {
        let container = try Fixture().container
        let insert = #"[{"insert": "Task", "set": {"title": "A", "note": "ok"}}]"#
        #expect(await Store(container, allowing: ["Item": "note == 'ok'"]).refusal(insert) == nil)
        let own = Store(container, allowing: ["Item": "note == 'ok'", "Task": "title == 'B'"])
        #expect(await own.refusal(insert)?.contains("rule for Task") == true)
    }

    /// A rule that doesn't work stops writes instead of allowing them.
    ///
    /// - Parameters:
    ///   - rules: The rules.
    ///   - reason: Words the refusal has to include.
    /// - Throws: An error when a store fails, which fails the test.
    @Test(arguments: [
        (["Account": "team == 7", "Acount": "team == 7"], "no entity Acount"),
        (["Account": "team === 7"], "rule for Account doesn't work"),
        (["Account": "taem == 7"], "taem"),
        ([:], "the rules allow nothing")
    ])
    func `a broken rule allows nothing`(rules: [String: String], reason: String) async throws {
        let bank = try await Bank()
        let store = Store(bank.container, allowing: rules)
        for change in [
            #"{"update": "Account", "where": "number == 1", "set": {"number": 6}}"#,
            #"{"insert": "Account", "set": {"number": 6, "team": 7}}"#
        ] {
            let refusal = try #require(await store.refusal("[\(change)]"))
            #expect(refusal.contains(reason), "\(refusal)")
        }
        #expect(try await bank.contents().contains("1 of 7"))
    }

    /// The rule for everything decides for an entity without a rule, and an entity the rule can't judge stays shut.
    ///
    /// - Throws: An error when a store fails, which fails the test.
    @Test func `one rule covers every entity`() async throws {
        let bank = try await Bank()
        let store = Store(bank.container, allowing: ["*": "team == 7", "Note": "text == 'ours'"])
        #expect(await store.refusal("""
        [{"update": "Account", "where": "number == 1", "set": {"number": 6}},
         {"insert": "Note", "set": {"text": "ours", "account": {"where": "number == 2"}}}]
        """) == nil)
        for (change, reason) in [
            (#"{"delete": "Account", "where": "number == 2"}"#, "rule for * leaves out"),
            (#"{"delete": "Note", "where": "text == 'theirs'"}"#, "rule for Note leaves out"),
            (#"{"insert": "Log", "set": {"text": "x"}}"#, "rule for * doesn't work on Log")
        ] {
            let refusal = try #require(await store.refusal("[\(change)]"))
            #expect(refusal.contains(reason), "\(refusal)")
        }
        #expect(try await bank.contents() == ["2 of 9", "6 of 7", "ours in 2", "ours in 6", "theirs in 2"])
    }

    /// With a block and nothing else, every write goes through but the blocked ones.
    ///
    /// - Throws: An error when a store fails, which fails the test.
    @Test func `writes what no rule blocks`() async throws {
        let bank = try await Bank()
        #expect(await Store(bank.container, blocking: ["Account": "team == 9"]).refusal("""
        [{"update": "Account", "where": "number == 1", "set": {"team": 8}}, {"insert": "Log", "set": {"text": "x"}},
         {"delete": "Note", "where": "text == 'theirs'"}]
        """) == nil)
        #expect(try await bank.contents() == ["1 of 8", "2 of 9", "ours in 1"])
    }

    /// A blocked object can't be written, made, or freed from the block, even where a rule allows everything.
    ///
    /// - Parameters:
    ///   - json: The changes.
    ///   - blocking: The blocks.
    ///   - reason: Words the refusal has to include.
    /// - Throws: An error when a store fails, which fails the test.
    @Test(arguments: [
        (#"[{"update": "Account", "where": "number == 2", "set": {"number": 5}}]"#, ["Account": "team == 9"], "update"),
        (#"[{"delete": "Account", "where": "number == 2"}]"#, ["Account": "team == 9"], "would delete Account"),
        (#"[{"update": "Account", "where": "number == 2", "set": {"team": 7}}]"#, ["Account": "team == 9"], "update"),
        (#"[{"update": "Account", "where": "number == 1", "set": {"team": 9}}]"#, ["Account": "team == 9"], "leave"),
        (#"[{"insert": "Account", "set": {"team": 9}}]"#, ["Account": "team == 9"], "a new Account"),
        // A cascade that reaches a blocked entity.
        (#"[{"delete": "Account", "where": "number == 1"}]"#, ["Note": "TRUEPREDICATE"], "would delete Note"),
        // A block on everything counts along with the entity's own.
        (#"[{"delete": "Note", "where": "text == 'ours'"}]"#, ["Note": "text == 'x'", "*": "text == 'ours'"], "for *"),
        // An empty value is a value other than 7.
        (#"[{"insert": "Account", "set": {"number": 5}}]"#, ["Account": "team != 7"], "a new Account"),
        (#"[{"update": "Account", "where": "number == 3", "set": {"team": 7}}]"#, ["Account": "team != 7"], "update"),
        // A block that doesn't work blocks everything the block covers.
        (#"[{"insert": "Log", "set": {"text": "x"}}]"#, ["*": "team == 9"], "for * doesn't work on Log"),
        (#"[{"delete": "Account", "where": "number == 1"}]"#, ["Account": "taem == 9"], "for Account doesn't work"),
        (#"[{"insert": "Log", "set": {"text": "x"}}]"#, ["Acount": "team == 9"], "no entity Acount")
    ])
    func `a block beats a rule that allows`(json: String, blocking: [String: String], reason: String) async throws {
        let bank = try await Bank()
        #expect(await Store(bank.container).refusal(#"[{"insert": "Account", "set": {"number": 3}}]"#) == nil)
        let before = try await bank.contents()
        for allowing in [nil, ["*": "TRUEPREDICATE"]] {
            let store = Store(bank.container, allowing: allowing, blocking: blocking)
            let refusal = try #require(await store.refusal(json))
            #expect(refusal.contains(reason), "\(refusal)")
        }
        #expect(try await bank.contents() == before)
    }

    /// A block on a parent entity still counts for a subentity with a block of its own.
    ///
    /// - Throws: An error when a store fails, which fails the test.
    @Test func `every block that covers an entity counts`() async throws {
        let store = try Store(Fixture().container, blocking: ["Item": "note == 'x'", "Task": "title == 'y'"])
        for values in [#"{"title": "a", "note": "x"}"#, #"{"title": "y", "note": "b"}"#] {
            #expect(await store.refusal(#"[{"insert": "Task", "set": \#(values)}]"#) != nil)
        }
        #expect(await store.refusal(#"[{"insert": "Task", "set": {"title": "a", "note": "b"}}]"#) == nil)
    }

    /// The overview tells the command line what the rules are.
    ///
    /// - Throws: An error when a store fails, which fails the test.
    @Test func `the overview lists the rules`() async throws {
        let bank = try await Bank()
        let store = Store(bank.container, allowing: Self.team, blocking: ["Log": "TRUEPREDICATE"])
        guard case let .overview(stores) = await store.answer(.overview) else {
            Issue.record("no overview")
            return
        }
        #expect(stores.map(\.allowing) == [Self.team])
        #expect(stores.map(\.blocking) == [["Log": "TRUEPREDICATE"]])
    }
}

private extension Store {
    /// Applies changes written as JSON.
    ///
    /// - Parameter json: An array of changes.
    /// - Returns: The reason for a refusal, or `nil` when the changes were saved.
    func refusal(_ json: String) async -> String? {
        do {
            let changes = try JSONDecoder().decode([Change].self, from: Data(json.utf8))
            guard case let .refused(reason) = await answer(.apply(changes)) else { return nil }
            return reason
        } catch {
            Issue.record("\(json) isn't an array of changes: \(error)")
            return nil
        }
    }
}

/// Accounts with a unique number, and notes that go when their account goes.
///
/// The store starts with account 1 of team 7 and account 2 of team 9, with a note each.
private struct Bank {
    /// The container.
    let container: NSPersistentContainer

    /// Creates the store and fills the store in.
    ///
    /// - Throws: An error when the store doesn't load or fill.
    init() async throws {
        let container = NSPersistentContainer(name: "Bank", managedObjectModel: Self.model)
        // Unique values need SQLite, which can live in memory.
        let description = NSPersistentStoreDescription(url: URL(fileURLWithPath: "/dev/null"))
        container.persistentStoreDescriptions = [description]
        var failure: (any Error)?
        container.loadPersistentStores { failure = $1 }
        if let failure {
            throw failure
        }
        self.container = container
        #expect(await Store(container).refusal("""
        [{"insert": "Account", "as": "a", "set": {"number": 1, "team": 7}},
         {"insert": "Account", "as": "b", "set": {"number": 2, "team": 9}},
         {"insert": "Note", "set": {"text": "ours", "account": {"ref": "a"}}},
         {"insert": "Note", "set": {"text": "theirs", "account": {"ref": "b"}}}]
        """) == nil)
    }

    /// Reads everything in the store.
    ///
    /// - Returns: A line for each account and note, in order.
    /// - Throws: An error when a fetch fails.
    func contents() async throws -> [String] {
        let context = container.newBackgroundContext()
        return try await context.perform {
            let accounts = try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "Account"))
            let notes = try context.fetch(NSFetchRequest<NSManagedObject>(entityName: "Note"))
            return (accounts.map { "\($0.value(forKey: "number") ?? "") of \($0.value(forKey: "team") ?? "")" }
                + notes.map { "\($0.value(forKey: "text") ?? "") in \($0.value(forKeyPath: "account.number") ?? "")" })
                .sorted()
        }
    }

    /// The model, which Core Data freezes once a container uses the model, so sharing one is safe.
    private nonisolated(unsafe) static let model: NSManagedObjectModel = {
        let account = entity("Account", ["number": .integer64AttributeType, "team": .integer64AttributeType])
        let note = entity("Note", ["text": .stringAttributeType])
        let notes = NSRelationshipDescription()
        notes.name = "notes"
        notes.destinationEntity = note
        notes.deleteRule = .cascadeDeleteRule
        let owner = NSRelationshipDescription()
        owner.name = "account"
        owner.destinationEntity = account
        owner.maxCount = 1
        notes.inverseRelationship = owner
        owner.inverseRelationship = notes
        account.properties.append(notes)
        account.uniquenessConstraints = [["number"]]
        note.properties.append(owner)
        let model = NSManagedObjectModel()
        model.entities = [account, note, entity("Log", ["text": .stringAttributeType])]
        return model
    }()

    /// Builds an entity.
    ///
    /// - Parameters:
    ///   - name: The entity's name.
    ///   - attributes: Each attribute's type, by name.
    /// - Returns: The entity.
    private static func entity(_ name: String, _ attributes: [String: NSAttributeType]) -> NSEntityDescription {
        let entity = NSEntityDescription()
        entity.name = name
        entity.properties = attributes.map { name, type in
            let attribute = NSAttributeDescription()
            attribute.name = name
            attribute.attributeType = type
            return attribute
        }
        return entity
    }
}
