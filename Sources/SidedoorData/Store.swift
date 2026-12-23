#if targetEnvironment(simulator) || os(macOS)
    import CoreData
    import SidedoorCatch
    import SidedoorWire

    /// Answers commands against one Core Data store coordinator.
    ///
    /// Reads and writes go through background contexts, as an app's own sync does, so saves are validated and
    /// reach the view context by whatever route the app has set up.
    public struct Store: Sendable {
        /// What the command line calls the store.
        public let name: String
        /// The app's coordinator, which every context the app reads or writes with shares.
        let coordinator: NSPersistentStoreCoordinator
        /// The container's view context, or `nil` when the app gave a coordinator alone.
        let viewContext: NSManagedObjectContext?
        /// Which objects an `apply` may write, or `nil` for all.
        let rules: Rules?
        /// Makes the context each `apply` writes with.
        let makeContext: @Sendable () -> NSManagedObjectContext

        /// Creates a store from a container.
        ///
        /// - Parameters:
        ///   - container: The app's container.
        ///   - name: What the command line calls the store, or `nil` for the container's name.
        ///   - allowing: Which objects an `apply` may write: a predicate for each entity, by name, with `"*"` for
        ///     every entity that has none. `nil` allows every write, and an empty dictionary none.
        ///   - blocking: Which objects an `apply` may not write, in the same form. A block beats `allowing`.
        ///   - makeContext: Makes a new context for each `apply`, or `nil` for the container's own.
        public init(
            _ container: NSPersistentContainer,
            as name: String? = nil,
            allowing: [String: String]? = nil,
            blocking: [String: String]? = nil,
            writingWith makeContext: (@Sendable () -> NSManagedObjectContext)? = nil
        ) {
            self.name = name ?? container.name
            coordinator = container.persistentStoreCoordinator
            viewContext = container.viewContext
            rules = Rules(allowing: allowing, blocking: blocking)
            self.makeContext = makeContext ?? { container.newBackgroundContext() }
        }

        /// Creates a store from a coordinator, for an app that builds its contexts without a container.
        ///
        /// - Parameters:
        ///   - coordinator: The app's coordinator.
        ///   - name: What the command line calls the store.
        ///   - allowing: Which objects an `apply` may write: a predicate for each entity, by name, with `"*"` for
        ///     every entity that has none. `nil` allows every write, and an empty dictionary none.
        ///   - blocking: Which objects an `apply` may not write, in the same form. A block beats `allowing`.
        ///   - makeContext: Makes a new context for each `apply`, or `nil` for a plain one.
        public init(
            _ coordinator: NSPersistentStoreCoordinator,
            as name: String,
            allowing: [String: String]? = nil,
            blocking: [String: String]? = nil,
            writingWith makeContext: (@Sendable () -> NSManagedObjectContext)? = nil
        ) {
            self.name = name
            self.coordinator = coordinator
            viewContext = nil
            rules = Rules(allowing: allowing, blocking: blocking)
            self.makeContext = makeContext ?? { coordinator.newContext() }
        }

        /// Carries out a command.
        ///
        /// - Parameter command: The command.
        /// - Returns: The answer, or ``Reply/refused(_:)`` with the reason there isn't one.
        public func answer(_ command: Command) async -> Reply {
            do {
                switch command {
                case .overview: return try await .overview([overview()])
                case let .describe(entity): return try .entity(detail(entity))
                case let .fetch(query): return try await .page(fetch(query))
                case let .apply(changes): return try await .applied(apply(changes))
                }
            } catch {
                return .refused(Refusal(error).message)
            }
        }

        /// Reads the objects a query asks for.
        ///
        /// - Parameter query: The query.
        /// - Returns: The objects, and how many match in all.
        /// - Throws: ``Refusal`` for an unknown entity, or an error from Core Data.
        private func fetch(_ query: Query) async throws -> Page {
            let context = coordinator.newContext()
            return try await context.perform {
                let entity = try coordinator.managedObjectModel.entity(named: query.entity)
                guard query.limit > 0 else { throw Refusal("the limit has to be 1 or more, not \(query.limit)") }
                let sort = query.sort.map { key in
                    NSSortDescriptor(
                        key: key.hasPrefix("-") ? String(key.dropFirst()) : key,
                        ascending: !key.hasPrefix("-")
                    )
                }
                let objects = try context.objects(
                    of: entity,
                    matching: query.predicate,
                    sort: sort,
                    limit: query.limit
                )
                // Counting comes after the fetch, which has already refused a predicate that would raise.
                let total = try context.count(for: NSManagedObjectContext.request(entity, matching: query.predicate))
                return Page(total: total, objects: objects.map(Page.Object.init))
            }
        }

        /// Makes every change in one context and saves once.
        ///
        /// - Parameter changes: The changes, in order.
        /// - Returns: What each change did.
        /// - Throws: ``Refusal`` for a change that can't be made, or the save's error; nothing is saved.
        private func apply(_ changes: [Change]) async throws -> [Applied] {
            let context = makeContext()
            let applied = try await context.perform {
                // Rolling back a context in use elsewhere would throw away the app's own unsaved work.
                guard !context.hasChanges else {
                    throw Refusal("the context from `writingWith` already has unsaved changes; return a new context")
                }
                let restore = rules?.ready(context)
                defer { restore?() }
                do {
                    var changer = Changer(context: context, model: coordinator.managedObjectModel)
                    let applied = try changer.make(changes)
                    try rules?.check(context, model: coordinator.managedObjectModel)
                    try context.save()
                    return applied
                } catch {
                    // The error's wording reads the objects at fault, so word the error before they roll back.
                    let refusal = Refusal(error)
                    context.rollback()
                    throw refusal
                }
            }
            // The save has queued the merge into each main-queue context, whether Core Data merges by itself or
            // the app does on hearing of the save. Once the main queue settles, the screens have redrawn too.
            await MainQueue.settle()
            return applied
        }
    }

    extension NSPersistentStoreCoordinator {
        /// Makes a background context on the coordinator.
        ///
        /// - Returns: The context.
        func newContext() -> NSManagedObjectContext {
            let context = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
            context.persistentStoreCoordinator = self
            return context
        }
    }

    extension NSManagedObjectContext {
        /// Fetches an entity's objects, reporting a bad predicate or sort key instead of ending the app.
        ///
        /// - Parameters:
        ///   - entity: The entity.
        ///   - predicate: A filter in `NSPredicate`'s format.
        ///   - sort: The order.
        ///   - limit: The most objects to return, or 0 for all.
        /// - Returns: The objects.
        /// - Throws: The reason the predicate, the sort or the fetch failed.
        func objects(
            of entity: NSEntityDescription,
            matching predicate: String?,
            sort: NSSortDescriptor? = nil,
            limit: Int = 0
        ) throws -> [NSManagedObject] {
            let request = try Self.request(entity, matching: predicate)
            request.sortDescriptors = sort.map { [$0] }
            request.fetchLimit = limit
            var error: NSError?
            guard let objects = SDRFetch(self, request, &error) else {
                throw error ?? Refusal("the fetch failed")
            }
            return objects
        }

        /// Builds a fetch request for an entity, subentities included.
        ///
        /// - Parameters:
        ///   - entity: The entity.
        ///   - predicate: A filter in `NSPredicate`'s format.
        /// - Returns: The request.
        /// - Throws: ``Refusal`` when the predicate doesn't parse.
        static func request(
            _ entity: NSEntityDescription,
            matching predicate: String?
        ) throws -> NSFetchRequest<any NSFetchRequestResult> {
            let request = NSFetchRequest<any NSFetchRequestResult>(entityName: entity.name ?? "")
            if let predicate {
                var error: NSError?
                request.predicate = SDRParsePredicate(predicate, &error)
                if let error {
                    throw Refusal("the predicate \(predicate) didn't parse: \(error.localizedDescription)")
                }
            }
            return request
        }
    }

    extension Page.Object {
        /// The most IDs listed for a to-many relationship.
        private static let listed = 20

        /// Reads an object's values.
        ///
        /// - Parameter object: The object, on its context's queue.
        init(_ object: NSManagedObject) {
            self.init(
                id: object.objectID.uriRepresentation().absoluteString,
                entity: object.entity.name ?? "",
                attributes: object.entity.attributesByName.mapValues { $0.json(object.value(forKey: $0.name)) },
                relationships: object.entity.relationshipsByName.mapValues { relationship in
                    guard relationship.isToMany else {
                        return (object.value(forKey: relationship.name) as? NSManagedObject)
                            .map { .string($0.objectID.uriRepresentation().absoluteString) } ?? .null
                    }
                    let ids = object.objectIDs(forRelationshipNamed: relationship.name)
                    let first = ids.prefix(Self.listed).map { JSONValue.string($0.uriRepresentation().absoluteString) }
                    return .object(["count": .integer(Int64(ids.count)), "ids": .array(first)])
                }
            )
        }
    }
#endif
