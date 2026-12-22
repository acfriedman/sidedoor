import CoreData
import SidedoorData
import SidedoorWire
import Testing

/// A small to-do app's store, which most tests read and change.
struct Fixture {
    /// The app's container, on a SQLite store that lives in memory.
    let container: NSPersistentContainer
    /// The store under test.
    let store: Store

    /// Creates an empty store.
    ///
    /// - Throws: An error when the store doesn't load.
    init() throws {
        let container = NSPersistentContainer(name: "Fixture", managedObjectModel: Self.model)
        // SQLite rather than the in-memory store type, since only SQLite raises for a key it can't find.
        let description = NSPersistentStoreDescription(url: URL(fileURLWithPath: "/dev/null"))
        description.shouldAddStoreAsynchronously = false
        container.persistentStoreDescriptions = [description]
        var failure: (any Error)?
        container.loadPersistentStores { failure = $1 }
        if let failure {
            throw failure
        }
        self.container = container
        store = Store(container)
    }

    /// Applies changes written as JSON.
    ///
    /// - Parameter json: An array of changes.
    /// - Returns: What each change did.
    /// - Throws: An error when the JSON is wrong or the store refuses.
    @discardableResult
    func apply(_ json: String) async throws -> [Applied] {
        let reply = try await store.answer(.apply(JSONDecoder().decode([Change].self, from: Data(json.utf8))))
        guard case let .applied(applied) = reply else { throw Refused(reply: reply) }
        return applied
    }

    /// Applies changes the store should refuse.
    ///
    /// - Parameter json: An array of changes.
    /// - Returns: The reason for the refusal.
    /// - Throws: An error when the JSON is wrong or the store didn't refuse.
    func refusal(_ json: String) async throws -> String {
        let reply = try await store.answer(.apply(JSONDecoder().decode([Change].self, from: Data(json.utf8))))
        guard case let .refused(reason) = reply else { throw Refused(reply: reply) }
        return reason
    }

    /// Fetches objects.
    ///
    /// - Parameter query: The query.
    /// - Returns: The page.
    /// - Throws: An error when the store refuses.
    func fetch(_ query: Query) async throws -> Page {
        let reply = await store.answer(.fetch(query))
        guard case let .page(page) = reply else { throw Refused(reply: reply) }
        return page
    }

    /// An answer other than the one a test needs.
    struct Refused: Error {
        /// The answer.
        let reply: Reply
    }

    /// The model, shared because Core Data warns when two models claim the same class.
    ///
    /// Core Data freezes a model once a container uses the model, so sharing one across threads is safe.
    private nonisolated(unsafe) static let model: NSManagedObjectModel = {
        let list = entity("List", [attribute("name", .stringAttributeType, optional: false)])
        let task = entity("Task", [
            attribute("title", .stringAttributeType, optional: false),
            attribute("isDone", .booleanAttributeType, default: false),
            attribute("dueAt", .dateAttributeType),
            attribute("priority", .integer16AttributeType),
            attribute("cost", .decimalAttributeType),
            attribute("weight", .doubleAttributeType),
            attribute("key", .UUIDAttributeType),
            attribute("photo", .binaryDataAttributeType)
        ])
        let item = entity("Item", [attribute("note", .stringAttributeType)])
        item.isAbstract = true
        item.subentities = [task]

        let owner = NSRelationshipDescription()
        owner.name = "list"
        owner.destinationEntity = list
        owner.maxCount = 1
        let tasks = NSRelationshipDescription()
        tasks.name = "tasks"
        tasks.destinationEntity = task
        tasks.isOrdered = true
        tasks.deleteRule = .cascadeDeleteRule
        owner.inverseRelationship = tasks
        tasks.inverseRelationship = owner
        list.properties.append(tasks)
        task.properties.append(owner)

        let model = NSManagedObjectModel()
        model.entities = [list, item, task]
        return model
    }()

    /// Builds an entity.
    ///
    /// - Parameters:
    ///   - name: The entity's name.
    ///   - properties: The entity's attributes.
    /// - Returns: The entity.
    private static func entity(_ name: String, _ properties: [NSPropertyDescription]) -> NSEntityDescription {
        let entity = NSEntityDescription()
        entity.name = name
        entity.properties = properties
        return entity
    }

    /// Builds an attribute.
    ///
    /// - Parameters:
    ///   - name: The attribute's name.
    ///   - type: The attribute's type.
    ///   - optional: Whether the attribute can be left empty.
    ///   - value: The value a new object starts with.
    /// - Returns: The attribute.
    private static func attribute(
        _ name: String,
        _ type: NSAttributeType,
        optional: Bool = true,
        default value: Any? = nil
    ) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.attributeType = type
        attribute.isOptional = optional
        attribute.defaultValue = value
        return attribute
    }
}
