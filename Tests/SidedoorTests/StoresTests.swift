import CoreData
import SidedoorClient
import SidedoorData
@testable import SidedoorKit
import SidedoorWire
import Testing

/// An app with more than one store, or with a coordinator and no container.
struct StoresTests {
    /// The overview lists every store, by name, or only the one asked for.
    ///
    /// - Throws: An error when the fixture fails, which fails the test.
    @Test func `overview lists every store`() async throws {
        let all = try collected(stores())
        guard case let .overview(overviews) = await all.answer(.overview) else {
            Issue.record("no overview")
            return
        }
        #expect(overviews.map(\.name) == ["History", "Notes"])
        #expect(overviews.map { $0.entities.map(\.name) } == [["Note", "Visit"], ["Note", "Tag"]])
        #expect(overviews.allSatisfy { $0.viewContextMergesSaves == nil })
        guard case let .overview(one) = await all.answer(.overview, in: "Notes") else {
            Issue.record("no overview")
            return
        }
        #expect(one.map(\.name) == ["Notes"])
    }

    /// An entity that only one store has needs no store name, and a shared one goes where the name says.
    ///
    /// - Throws: An error when the fixture fails, which fails the test.
    @Test func `the entity picks the store`() async throws {
        let all = try collected(stores())
        let text: [String: JSONValue] = ["text": .string("a")]
        guard case .applied = await all.answer(.apply([
            Change(.insert, "Visit", values: text),
            Change(.insert, "Note", values: text)
        ])) else {
            Issue.record("not applied")
            return
        }
        #expect(try await total("Note", in: "History", of: all) == 1)
        #expect(try await total("Note", in: "Notes", of: all) == 0)
        #expect(try await total("Visit", in: nil, of: all) == 1)
    }

    /// A command that could mean several stores, or none, is refused with what to do.
    ///
    /// - Parameters:
    ///   - entities: The entities to insert.
    ///   - name: The store named.
    ///   - reason: Words the refusal has to include.
    /// - Throws: An error when the fixture fails, which fails the test.
    @Test(arguments: [
        (["Note"], nil, "the stores History, Notes all have Note; pick one with --store"),
        (["Tag", "Visit"], nil, "no one store has all of Tag, Visit"),
        (["Tga"], nil, "no store has an entity Tga. History has Note, Visit; Notes has Note, Tag"),
        (["Visit"], "Notes", "the model has no entity Visit"),
        (["Note"], "Nope", "no store Nope; its stores are History, Notes")
    ] as [([String], String?, String)])
    func `refuses an unclear store`(entities: [String], name: String?, reason: String) async throws {
        let all = try collected(stores())
        guard case let .refused(message) = await all.answer(.apply(entities.map { Change(.insert, $0) }), in: name)
        else {
            Issue.record("not refused")
            return
        }
        #expect(message.contains(reason), "\(message)")
    }

    /// A save that breaks several rules at once is refused with every one of them.
    ///
    /// - Throws: An error when the fixture fails, which fails the test.
    @Test func `names every missing value`() async throws {
        let store = try Store(Self.coordinator(["Note"], required: ["author", "text"]), as: "Notes")
        guard case let .refused(message) = await store.answer(.apply([Change(.insert, "Note")])) else {
            Issue.record("not refused")
            return
        }
        #expect(message.contains("Note.author") && message.contains("Note.text"), "\(message)")
    }

    /// A store opened again under the same name takes the place of the first.
    ///
    /// - Throws: An error when the fixture fails, which fails the test.
    @Test func `opening a name again replaces the store`() async throws {
        var all = try collected(stores())
        try all.add(Store(Self.coordinator(["Fresh"]), as: "Notes"))
        #expect(try await total("Fresh", in: "Notes", of: all) == 0)
    }

    /// Collects stores as a door does.
    ///
    /// - Parameter stores: The stores.
    /// - Returns: The collection.
    private func collected(_ stores: [Store]) -> Stores {
        var all = Stores()
        for store in stores {
            all.add(store)
        }
        return all
    }

    /// Counts an entity's objects.
    ///
    /// - Parameters:
    ///   - entity: The entity.
    ///   - name: The store to count in, or `nil` to let the entity decide.
    ///   - stores: The stores.
    /// - Returns: The count, or `nil` when the stores refuse.
    /// - Throws: Nothing itself; the mark lets a test count inside `#expect(try …)`.
    private func total(_ entity: String, in name: String?, of stores: Stores) async throws -> Int? {
        guard case let .page(page) = await stores.answer(.fetch(Query(entity)), in: name) else { return nil }
        return page.total
    }

    /// An app's own main-queue context, which merges on hearing of a save, has merged when apply answers.
    ///
    /// - Throws: An error when the fixture fails, which fails the test.
    @Test @MainActor func `a context that merges by itself has merged when apply answers`() async throws {
        let coordinator = try Self.coordinator(["Note"])
        let screen = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        screen.persistentStoreCoordinator = coordinator
        let observer = NotificationCenter.default.addObserver(
            forName: NSManagedObjectContext.didSaveObjectsNotification,
            object: nil,
            queue: nil
        ) { [screen] save in
            guard (save.object as? NSManagedObjectContext)?.persistentStoreCoordinator == screen
                .persistentStoreCoordinator else { return }
            nonisolated(unsafe) let save = save
            screen.perform { screen.mergeChanges(fromContextDidSave: save) }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        let store = Store(coordinator, as: "Notes")

        _ = await store.answer(.apply([Change(.insert, "Note", values: ["text": .string("a")])]))
        let note = try #require(try screen.fetch(NSFetchRequest<NSManagedObject>(entityName: "Note")).first)
        #expect(note.value(forKey: "text") as? String == "a")
        let update = Change(.update, "Note", target: .matching("TRUEPREDICATE"), values: ["text": .string("b")])
        _ = await store.answer(.apply([update]))
        #expect(note.value(forKey: "text") as? String == "b")
    }

    /// A screen that hears of a save through several turns of the main queue has heard when apply answers.
    ///
    /// - Throws: An error when the fixture fails, which fails the test.
    @Test func `apply answers after work that hops through the main queue`() async throws {
        let coordinator = try Self.coordinator(["Note"])
        let heard = Heard()
        let observer = NotificationCenter.default.addObserver(
            forName: NSManagedObjectContext.didSaveObjectsNotification,
            object: nil,
            queue: nil
        ) { save in
            guard (save.object as? NSManagedObjectContext)?.persistentStoreCoordinator == coordinator else { return }
            heard.mark(afterHops: 5)
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        let start = Date()
        _ = await Store(coordinator, as: "Notes").answer(.apply([Change(.insert, "Note")]))
        #expect(heard.isMarked)
        #expect(Date().timeIntervalSince(start) < 0.9, "the answer came from the time limit, not from the idle")
    }

    /// Stores opened at the same moment all answer through one session file.
    ///
    /// - Throws: An error when the fixture or the connection fails, which fails the test.
    @Test func `one door serves every store`() async throws {
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("SidedoorTests-\(UUID().uuidString)/session.json")
        let door = Door(session: file)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for store in try stores() {
                group.addTask { try await door.open(store) }
            }
            try await group.waitForAll()
        }
        let reply = try await Client(session: file).ask(.overview)
        await door.shut()
        guard case let .overview(overviews) = reply else {
            Issue.record("\(reply)")
            return
        }
        #expect(overviews.map(\.name) == ["History", "Notes"])
    }

    /// Two stores that share the entity `Note`, where `Tag` is only in the first and `Visit` in the second.
    ///
    /// - Returns: The stores, named `Notes` and `History`.
    /// - Throws: An error when a store doesn't load.
    private func stores() throws -> [Store] {
        try [
            Store(Self.coordinator(["Note", "Tag"]), as: "Notes"),
            Store(Self.coordinator(["Note", "Visit"]), as: "History")
        ]
    }

    /// Builds a coordinator with one empty store.
    ///
    /// - Parameters:
    ///   - entities: The names of the entities, each with the string `text`.
    ///   - required: The names of strings that need a value.
    /// - Returns: The coordinator.
    /// - Throws: An error when the store can't be added.
    private static func coordinator(
        _ entities: [String],
        required: Set<String> = []
    ) throws -> NSPersistentStoreCoordinator {
        let model = NSManagedObjectModel()
        model.entities = entities.map { name in
            let entity = NSEntityDescription()
            entity.name = name
            entity.properties = required.union(["text"]).sorted().map { key in
                let string = NSAttributeDescription()
                string.name = key
                string.attributeType = .stringAttributeType
                string.isOptional = !required.contains(key)
                return string
            }
            return entity
        }
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        try coordinator.addPersistentStore(
            ofType: NSSQLiteStoreType,
            configurationName: nil,
            at: URL(fileURLWithPath: "/dev/null")
        )
        return coordinator
    }
}

/// Whether a screen has heard of a save, readable from any thread so that reading doesn't wait for the main queue.
private final class Heard: @unchecked Sendable {
    /// Guards the mark.
    private let lock = NSLock()
    /// Whether the save reached the screen.
    private var marked = false

    /// Whether the save has reached the screen.
    var isMarked: Bool {
        lock.withLock { marked }
    }

    /// Notes that the save reached the screen, after some turns of the main queue.
    ///
    /// - Parameter hops: The number of turns, each slow enough that an answer waiting for only one arrives early.
    func mark(afterHops hops: Int) {
        guard hops > 0 else { return lock.withLock { marked = true } }
        DispatchQueue.main.async {
            Thread.sleep(forTimeInterval: 0.02)
            self.mark(afterHops: hops - 1)
        }
    }
}
