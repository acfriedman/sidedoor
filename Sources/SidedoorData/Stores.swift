#if targetEnvironment(simulator) || os(macOS)
    import SidedoorWire

    /// Every store an app has opened, answering each command from the store the command means.
    public struct Stores: Sendable {
        /// The stores, by name.
        private var named: [String: Store] = [:]

        /// Creates an empty collection.
        public init() {}

        /// Adds a store, replacing one of the same name, as when an app rebuilds its stores at sign-out.
        ///
        /// - Parameter store: The store.
        public mutating func add(_ store: Store) {
            named[store.name] = store
        }

        /// Carries out a command.
        ///
        /// - Parameters:
        ///   - command: The command.
        ///   - name: The name of the store to use, or `nil` to let the command's entities decide.
        /// - Returns: The answer, or ``Reply/refused(_:)`` with the reason there isn't one.
        public func answer(_ command: Command, in name: String? = nil) async -> Reply {
            do {
                let stores = try candidates(name)
                if case .overview = command {
                    return try await .overview(overviews(of: stores))
                }
                return try await store(for: command.entities, among: stores).answer(command)
            } catch {
                return .refused(Refusal(error).message)
            }
        }

        /// The stores a command may use.
        ///
        /// - Parameter name: The name of the store asked for, or `nil` for any.
        /// - Returns: The stores, by name.
        /// - Throws: ``Refusal`` when no store has the name.
        private func candidates(_ name: String?) throws -> [Store] {
            let all = named.values.sorted { $0.name < $1.name }
            guard let name else { return all }
            guard let store = named[name] else {
                throw Refusal("the app opened no store \(name); its stores are \(list(all.map(\.name)))")
            }
            return [store]
        }

        /// Describes stores one after another.
        ///
        /// - Parameter stores: The stores.
        /// - Returns: The overviews, in the stores' order.
        /// - Throws: An error from Core Data while counting.
        private func overviews(of stores: [Store]) async throws -> [Overview] {
            var overviews: [Overview] = []
            for store in stores {
                try await overviews.append(store.overview())
            }
            return overviews
        }

        /// Picks the one store that has every entity a command names.
        ///
        /// - Parameters:
        ///   - entities: The entities' names.
        ///   - stores: The stores to pick from.
        /// - Returns: The store.
        /// - Throws: ``Refusal`` when no store has them all, or several do.
        private func store(for entities: Set<String>, among stores: [Store]) throws -> Store {
            // A lone store words its own refusal, which lists the entities there are.
            if stores.count == 1 {
                return stores[0]
            }
            let matches = stores.filter { entities.isSubset(of: $0.entityNames) }
            if let match = matches.first, matches.count == 1 {
                return match
            }
            let wanted = list(entities)
            guard matches.isEmpty else {
                throw Refusal("the stores \(list(matches.map(\.name))) all have \(wanted); pick one with --store")
            }
            let known = stores.reduce(into: Set()) { $0.formUnion($1.entityNames) }
            let unknown = entities.subtracting(known)
            guard unknown.isEmpty else {
                let has = stores.map { "\($0.name) has \(list($0.entityNames))" }.joined(separator: "; ")
                throw Refusal("no store has an entity \(list(unknown)). \(has)")
            }
            throw Refusal("no one store has all of \(wanted); an apply saves to one store, so apply to each in turn")
        }

        /// Joins names for a message, in order.
        ///
        /// - Parameter names: The names.
        /// - Returns: Such as `Bookmarks, History`.
        private func list(_ names: some Sequence<String>) -> String {
            names.sorted().joined(separator: ", ")
        }
    }

    extension Store {
        /// The names of the model's entities.
        var entityNames: Set<String> {
            Set(coordinator.managedObjectModel.entitiesByName.keys)
        }
    }

    private extension Command {
        /// The names of the entities the command is about.
        var entities: Set<String> {
            switch self {
            case .overview: []
            case let .describe(entity): [entity]
            case let .fetch(query): [query.entity]
            case let .apply(changes): Set(changes.map(\.entity))
            }
        }
    }
#endif
