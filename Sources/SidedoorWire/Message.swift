#if targetEnvironment(simulator) || os(macOS)
    import Foundation

    /// What the command line asks of a running app.
    public struct Request: Codable, Hashable, Sendable {
        /// The secret from the app's ``Session``, which shows the asker can read the app's files.
        public var token: String
        /// What to do.
        public var command: Command
        /// The name of the store to use, or `nil` to let the entities decide.
        public var store: String?
        /// When the asker stops waiting.
        ///
        /// A suspended app reads the request only once the app is back in front, perhaps minutes later, and a
        /// change nobody is waiting for any more must not be made then.
        public var expires: Date

        /// Creates a request.
        ///
        /// - Parameters:
        ///   - token: The secret from the app's session file.
        ///   - command: What to do.
        ///   - store: The name of the store to use, or `nil` to let the entities decide.
        ///   - expires: When the asker stops waiting.
        public init(token: String, command: Command, store: String? = nil, expires: Date) {
            self.token = token
            self.command = command
            self.store = store
            self.expires = expires
        }
    }

    /// The things an app can be asked to do with its store.
    public enum Command: Codable, Hashable, Sendable {
        /// List each store's entities with their object counts.
        case overview
        /// Describe one entity's attributes and relationships.
        case describe(entity: String)
        /// Read objects.
        case fetch(Query)
        /// Make every change and save once, or make none.
        case apply([Change])
    }

    /// Which objects a fetch reads.
    public struct Query: Codable, Hashable, Sendable {
        /// The entity's name in the app's model.
        public var entity: String
        /// A filter in `NSPredicate`'s format, or `nil` for every object.
        public var predicate: String?
        /// The key path to sort by, with a leading `-` for descending, or `nil` for the store's order.
        public var sort: String?
        /// The most objects to return.
        public var limit: Int

        /// Creates a query.
        ///
        /// - Parameters:
        ///   - entity: The entity's name in the app's model.
        ///   - predicate: A filter in `NSPredicate`'s format.
        ///   - sort: The key path to sort by, with a leading `-` for descending.
        ///   - limit: The most objects to return.
        public init(_ entity: String, predicate: String? = nil, sort: String? = nil, limit: Int = 20) {
            self.entity = entity
            self.predicate = predicate
            self.sort = sort
            self.limit = limit
        }
    }

    /// What the app answers.
    public enum Reply: Codable, Hashable, Sendable {
        /// The answer to ``Command/overview``, one for each store.
        case overview([Overview])
        /// The answer to ``Command/describe(entity:)``.
        case entity(EntityDetail)
        /// The answer to ``Command/fetch(_:)``.
        case page(Page)
        /// The answer to ``Command/apply(_:)``, sent once the save is done.
        case applied([Applied])
        /// Why the app didn't do what was asked; the store is unchanged.
        case refused(String)
    }
#endif
