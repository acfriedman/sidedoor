#if targetEnvironment(simulator) || os(macOS)
    import CoreData
    import SidedoorCatch
    import SidedoorWire

    /// Makes changes in a context, which the caller saves or rolls back.
    ///
    /// Use a changer only on the context's own queue.
    struct Changer {
        /// The context to change.
        let context: NSManagedObjectContext
        /// The app's model.
        let model: NSManagedObjectModel
        /// The objects inserted so far that a change named.
        private var named: [String: NSManagedObject] = [:]

        /// Creates a changer.
        ///
        /// - Parameters:
        ///   - context: The context to change.
        ///   - model: The app's model.
        init(context: NSManagedObjectContext, model: NSManagedObjectModel) {
            self.context = context
            self.model = model
        }

        /// Makes changes in order.
        ///
        /// - Parameter changes: The changes.
        /// - Returns: What each change did, with IDs that stay the same after the save.
        /// - Throws: ``Refusal`` led by the number of the change that can't be made.
        mutating func make(_ changes: [Change]) throws -> [Applied] {
            var made: [[NSManagedObject]] = []
            for (index, change) in changes.enumerated() {
                do {
                    try made.append(make(change))
                } catch {
                    throw Refusal(
                        "change \(index + 1) (\(change.kind.rawValue) \(change.entity)): \(Refusal(error).message)"
                    )
                }
            }
            try context.obtainPermanentIDs(for: Array(context.insertedObjects))
            return zip(changes, made).map { change, objects in
                Applied(
                    kind: change.kind,
                    entity: change.entity,
                    alias: change.alias,
                    ids: objects.map { $0.objectID.uriRepresentation().absoluteString }
                )
            }
        }

        /// Makes one change.
        ///
        /// - Parameter change: The change.
        /// - Returns: The objects inserted, updated or deleted.
        /// - Throws: ``Refusal`` when the change can't be made.
        private mutating func make(_ change: Change) throws -> [NSManagedObject] {
            let entity = try model.entity(named: change.entity)
            guard let target = change.target else { return try [insert(entity, change)] }
            let objects = try objects(target, of: entity)
            guard !objects.isEmpty else { throw Refusal("no \(change.entity) matches \(target.text)") }
            for object in objects {
                if change.kind == .delete {
                    context.delete(object)
                } else {
                    try set(change.values, on: object)
                }
            }
            return objects
        }

        /// Inserts one object.
        ///
        /// - Parameters:
        ///   - entity: The object's entity.
        ///   - change: The change, for its values and the object's name.
        /// - Returns: The object.
        /// - Throws: ``Refusal`` for an abstract entity, a name already taken, or a value that doesn't fit.
        private mutating func insert(_ entity: NSEntityDescription, _ change: Change) throws -> NSManagedObject {
            guard !entity.isAbstract else {
                let names = entity.subentitiesByName.keys.sorted().joined(separator: ", ")
                throw Refusal("\(change.entity) is abstract; insert one of \(names)")
            }
            let object = NSEntityDescription.insertNewObject(forEntityName: change.entity, into: context)
            if let alias = change.alias {
                guard named[alias] == nil else { throw Refusal("an earlier change already used \"as\": \"\(alias)\"") }
                named[alias] = object
            }
            try set(change.values, on: object)
            return object
        }

        /// Sets attributes and relationships on an object.
        ///
        /// - Parameters:
        ///   - values: The values, by property name.
        ///   - object: The object.
        /// - Throws: ``Refusal`` for a property the entity lacks or a value that doesn't fit.
        private func set(_ values: [String: JSONValue], on object: NSManagedObject) throws {
            let entity = object.entity
            for (key, json) in values.sorted(by: { $0.key < $1.key }) {
                let value: Any?
                switch entity.propertiesByName[key] {
                case is NSDerivedAttributeDescription:
                    throw Refusal("\(entity.name ?? "").\(key) is derived, so Core Data sets the value")
                case let attribute as NSAttributeDescription:
                    value = try attribute.value(json)
                case let relationship as NSRelationshipDescription:
                    value = try related(json, by: relationship)
                default:
                    let names = (Array(entity.attributesByName.keys) + entity.relationshipsByName.keys).sorted()
                    throw Refusal(
                        "\(entity.name ?? "") has no \(key); its properties are \(names.joined(separator: ", "))"
                    )
                }
                var error: NSError?
                if !SDRSetValue(object, value, key, &error) {
                    throw error ?? Refusal("\(entity.name ?? "").\(key) couldn't be set")
                }
            }
        }

        /// Reads a relationship's new value.
        ///
        /// - Parameters:
        ///   - json: One reference, an array of references for a to-many relationship, or `null` to empty it.
        ///   - relationship: The relationship.
        /// - Returns: The object, or the set of objects in the kind of set the relationship keeps.
        /// - Throws: ``Refusal`` when a reference is malformed or doesn't match exactly one object.
        private func related(_ json: JSONValue, by relationship: NSRelationshipDescription) throws -> Any? {
            guard relationship.isToMany else {
                return json == .null ? nil : try object(json, for: relationship)
            }
            let objects: [NSManagedObject]
            switch json {
            case .null: objects = []
            case let .array(references): objects = try references.map { try object($0, for: relationship) }
            default: throw Refusal("\(relationship.name) holds many objects, so it takes an array of references")
            }
            return relationship.isOrdered ? NSOrderedSet(array: objects) : NSSet(array: objects)
        }

        /// Finds the one object a reference means.
        ///
        /// - Parameters:
        ///   - json: `{"ref": name}`, `{"id": id}` or `{"where": predicate}`.
        ///   - relationship: The relationship, whose destination the object must be.
        /// - Returns: The object.
        /// - Throws: ``Refusal`` when the reference is malformed or doesn't match exactly one object.
        private func object(_ json: JSONValue, for relationship: NSRelationshipDescription) throws -> NSManagedObject {
            guard let destination = relationship.destinationEntity else {
                throw Refusal("\(relationship.name) has no destination entity")
            }
            guard case let .object(reference) = json, reference.count == 1,
                  case let (key, .string(text))? = reference.first
            else {
                throw Refusal(
                    "\(relationship.name) takes {\"ref\": \"name\"}, {\"id\": \"x-coredata://…\"} or "
                        + "{\"where\": \"predicate\"}, not \(json)"
                )
            }
            let found: [NSManagedObject]
            switch key {
            case "ref":
                guard let object = named[text] else {
                    throw Refusal("no earlier insert is named \"\(text)\" with \"as\"")
                }
                guard object.entity.isKindOf(entity: destination) else {
                    throw Refusal("\"\(text)\" is a \(object.entity.name ?? ""), not a \(destination.name ?? "")")
                }
                found = [object]
            case "id": found = try objects(.id(text), of: destination)
            case "where": found = try objects(.matching(text), of: destination)
            default: throw Refusal("a reference takes \"ref\", \"id\" or \"where\", not \"\(key)\"")
            }
            guard let object = found.first, found.count == 1 else {
                throw Refusal("\(json) matches \(found.count) \(destination.name ?? "") objects; a reference needs one")
            }
            return object
        }

        /// Finds the objects a target means, counting changes not saved yet.
        ///
        /// - Parameters:
        ///   - target: The target.
        ///   - entity: The entity the objects must be.
        /// - Returns: The objects, empty when nothing matches.
        /// - Throws: ``Refusal`` for an ID that isn't this store's, or a predicate that fails.
        private func objects(_ target: Change.Target, of entity: NSEntityDescription) throws -> [NSManagedObject] {
            switch target {
            case let .matching(predicate):
                return try context.objects(of: entity, matching: predicate)
            case let .id(text):
                guard let url = URL(string: text), url.scheme == "x-coredata",
                      let id = context.persistentStoreCoordinator?.managedObjectID(forURIRepresentation: url)
                else {
                    throw Refusal("\(text) isn't an ID from this store; `fetch` prints each object's ID")
                }
                guard id.entity.isKindOf(entity: entity) else {
                    throw Refusal("\(text) is a \(id.entity.name ?? ""), not a \(entity.name ?? "")")
                }
                return (try? context.existingObject(with: id)).map { [$0] } ?? []
            }
        }
    }

    private extension Change.Target {
        /// The target as a message names it.
        var text: String {
            switch self {
            case let .id(id): id
            case let .matching(predicate): predicate
            }
        }
    }
#endif
