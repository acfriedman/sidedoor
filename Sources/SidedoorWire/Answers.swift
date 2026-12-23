#if targetEnvironment(simulator) || os(macOS)
    import Foundation

    /// One store at a glance.
    public struct Overview: Codable, Hashable, Sendable {
        /// One entity and how much of it there is.
        public struct Entity: Codable, Hashable, Sendable {
            /// The entity's name.
            public var name: String
            /// How many objects the store holds, subentities included.
            public var count: Int

            /// Creates an entry.
            ///
            /// - Parameters:
            ///   - name: The entity's name.
            ///   - count: How many objects the store holds.
            public init(name: String, count: Int) {
                self.name = name
                self.count = count
            }
        }

        /// What the command line calls the store.
        public var name: String
        /// Every entity, by name.
        public var entities: [Entity]
        /// Where the store's files are.
        public var files: [String]
        /// Whether the view context merges other contexts' saves by itself.
        ///
        /// When `false`, screens change only if the app merges saves in its own code. The value is `nil` for a
        /// store opened from a coordinator, where only the app knows its contexts.
        public var viewContextMergesSaves: Bool?
        /// Which objects an apply may write: a predicate for each entity, or `nil` when every write is allowed.
        public var allowing: [String: String]?
        /// Which objects an apply may not write, whatever `allowing` says, or `nil` for none.
        public var blocking: [String: String]?

        /// Creates an overview.
        ///
        /// - Parameters:
        ///   - name: What the command line calls the store.
        ///   - entities: Every entity, by name.
        ///   - files: Where the store's files are.
        ///   - viewContextMergesSaves: Whether the view context merges other contexts' saves by itself.
        ///   - allowing: Which objects an apply may write, or `nil` when every write is allowed.
        ///   - blocking: Which objects an apply may not write, or `nil` for none.
        public init(
            name: String,
            entities: [Entity],
            files: [String],
            viewContextMergesSaves: Bool?,
            allowing: [String: String]?,
            blocking: [String: String]?
        ) {
            self.name = name
            self.entities = entities
            self.files = files
            self.viewContextMergesSaves = viewContextMergesSaves
            self.allowing = allowing
            self.blocking = blocking
        }
    }

    /// What one entity's objects can hold, inherited properties included.
    public struct EntityDetail: Codable, Hashable, Sendable {
        /// The entity's name.
        public var name: String
        /// Whether the entity is abstract, so only its subentities can be inserted.
        public var isAbstract: Bool
        /// The names of the entities that inherit from this one.
        public var subentities: [String]
        /// The attributes, by name.
        public var attributes: [Attribute]
        /// The relationships, by name.
        public var relationships: [Relationship]
        /// The sets of attributes whose values must be unique together.
        public var uniqueness: [[String]]

        /// Creates a description of an entity.
        ///
        /// - Parameters:
        ///   - name: The entity's name.
        ///   - isAbstract: Whether the entity is abstract.
        ///   - subentities: The names of the entities that inherit from this one.
        ///   - attributes: The attributes, by name.
        ///   - relationships: The relationships, by name.
        ///   - uniqueness: The sets of attributes whose values must be unique together.
        public init(
            name: String,
            isAbstract: Bool,
            subentities: [String],
            attributes: [Attribute],
            relationships: [Relationship],
            uniqueness: [[String]]
        ) {
            self.name = name
            self.isAbstract = isAbstract
            self.subentities = subentities
            self.attributes = attributes
            self.relationships = relationships
            self.uniqueness = uniqueness
        }

        /// One attribute.
        public struct Attribute: Codable, Hashable, Sendable {
            /// The attribute's name.
            public var name: String
            /// The attribute's type, such as `string` or `date`.
            public var type: String
            /// Whether the attribute can be left empty.
            public var isOptional: Bool
            /// The value a new object starts with, or `nil` when there is none.
            public var defaultValue: JSONValue?

            /// Creates a description of an attribute.
            ///
            /// - Parameters:
            ///   - name: The attribute's name.
            ///   - type: The attribute's type.
            ///   - isOptional: Whether the attribute can be left empty.
            ///   - defaultValue: The value a new object starts with.
            public init(name: String, type: String, isOptional: Bool, defaultValue: JSONValue?) {
                self.name = name
                self.type = type
                self.isOptional = isOptional
                self.defaultValue = defaultValue
            }
        }

        /// One relationship.
        public struct Relationship: Codable, Hashable, Sendable {
            /// The relationship's name.
            public var name: String
            /// The entity the relationship points to.
            public var destination: String
            /// Whether the relationship holds many objects.
            public var isToMany: Bool
            /// Whether the relationship can be left empty.
            public var isOptional: Bool
            /// The relationship that points back, or `nil` when there is none.
            public var inverse: String?

            /// Creates a description of a relationship.
            ///
            /// - Parameters:
            ///   - name: The relationship's name.
            ///   - destination: The entity the relationship points to.
            ///   - isToMany: Whether the relationship holds many objects.
            ///   - isOptional: Whether the relationship can be left empty.
            ///   - inverse: The relationship that points back.
            public init(name: String, destination: String, isToMany: Bool, isOptional: Bool, inverse: String?) {
                self.name = name
                self.destination = destination
                self.isToMany = isToMany
                self.isOptional = isOptional
                self.inverse = inverse
            }
        }
    }

    /// The objects a fetch read.
    public struct Page: Codable, Hashable, Sendable {
        /// How many objects match, including any past the limit.
        public var total: Int
        /// The objects, up to the limit.
        public var objects: [Object]

        /// Creates a page.
        ///
        /// - Parameters:
        ///   - total: How many objects match.
        ///   - objects: The objects, up to the limit.
        public init(total: Int, objects: [Object]) {
            self.total = total
            self.objects = objects
        }

        /// One object's values.
        public struct Object: Codable, Hashable, Sendable {
            /// The object's ID, which a change or a reference can use.
            public var id: String
            /// The object's own entity, which may be a subentity of the one asked for.
            public var entity: String
            /// Every attribute's value.
            public var attributes: [String: JSONValue]
            /// Every relationship: an ID or `null` for one object, a count and the first IDs for many.
            public var relationships: [String: JSONValue]

            /// Creates an object's values.
            ///
            /// - Parameters:
            ///   - id: The object's ID.
            ///   - entity: The object's own entity.
            ///   - attributes: Every attribute's value.
            ///   - relationships: Every relationship.
            public init(
                id: String,
                entity: String,
                attributes: [String: JSONValue],
                relationships: [String: JSONValue]
            ) {
                self.id = id
                self.entity = entity
                self.attributes = attributes
                self.relationships = relationships
            }
        }
    }

    /// What one change did.
    public struct Applied: Codable, Hashable, Sendable {
        /// What the change did to the objects.
        public var kind: Change.Kind
        /// The entity the change named.
        public var entity: String
        /// The name the change gave an inserted object.
        public var alias: String?
        /// The IDs of the objects inserted, updated or deleted.
        public var ids: [String]

        /// Creates a record of a change.
        ///
        /// - Parameters:
        ///   - kind: What the change did to the objects.
        ///   - entity: The entity the change named.
        ///   - alias: The name the change gave an inserted object.
        ///   - ids: The IDs of the objects inserted, updated or deleted.
        public init(kind: Change.Kind, entity: String, alias: String?, ids: [String]) {
            self.kind = kind
            self.entity = entity
            self.alias = alias
            self.ids = ids
        }
    }
#endif
