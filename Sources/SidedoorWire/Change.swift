#if targetEnvironment(simulator) || os(macOS)
    import Foundation

    /// One step of an `apply`: objects to insert, update or delete.
    ///
    /// In JSON, the step's kind is the key that names the entity, as in
    /// `{"insert": "Task", "as": "milk", "set": {"title": "Milk"}}` or
    /// `{"delete": "Task", "where": "isDone == YES"}`.
    public struct Change: Hashable, Sendable {
        /// What the step does to the objects.
        public enum Kind: String, Codable, CaseIterable, Sendable {
            /// Creates one object.
            case insert
            /// Sets values on objects already in the store.
            case update
            /// Deletes objects from the store.
            case delete
        }

        /// What the step does.
        public var kind: Kind
        /// The entity's name in the app's model.
        public var entity: String
        /// A name later steps can refer to an inserted object by.
        public var alias: String?
        /// The objects an update or a delete acts on, `nil` for an insert.
        public var target: Target?
        /// The attributes and relationships to set, by name.
        public var values: [String: JSONValue]

        /// Creates a step.
        ///
        /// - Parameters:
        ///   - kind: What the step does.
        ///   - entity: The entity's name in the app's model.
        ///   - alias: A name later steps can refer to an inserted object by.
        ///   - target: The objects an update or a delete acts on.
        ///   - values: The attributes and relationships to set, by name.
        public init(
            _ kind: Kind,
            _ entity: String,
            alias: String? = nil,
            target: Target? = nil,
            values: [String: JSONValue] = [:]
        ) {
            self.kind = kind
            self.entity = entity
            self.alias = alias
            self.target = target
            self.values = values
        }

        /// Which existing objects a step acts on.
        public enum Target: Hashable, Sendable {
            /// The one object with an ID that `fetch` or `apply` printed.
            case id(String)
            /// Every object a predicate matches, in `NSPredicate`'s format.
            case matching(String)
        }
    }

    extension Change: Codable {
        /// Reads a step, refusing a key or a mix of keys that means nothing.
        ///
        /// - Parameter decoder: The decoder.
        /// - Throws: `DecodingError` that says what the step got wrong.
        ///
        /// The reader is strict because a misspelled key would otherwise be a change that silently did less.
        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: Key.self)
            /// A decoding error about this step.
            func wrong(_ message: String) -> DecodingError {
                .dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: message))
            }

            let known = Kind.allCases.map(\.rawValue) + Key.details.map(\.stringValue)
            if let stray = container.allKeys.map(\.stringValue).sorted().first(where: { !known.contains($0) }) {
                throw wrong("unknown key \"\(stray)\"; a change takes \(known.joined(separator: ", "))")
            }
            let kinds = Kind.allCases.filter { container.contains(Key($0.rawValue)) }
            guard let kind = kinds.first, kinds.count == 1 else {
                throw wrong("a change needs exactly one of insert, update or delete, naming the entity")
            }
            let id = try container.decodeIfPresent(String.self, forKey: .id)
            let predicate = try container.decodeIfPresent(String.self, forKey: .predicate)
            try self.init(
                kind,
                container.decode(String.self, forKey: Key(kind.rawValue)),
                alias: container.decodeIfPresent(String.self, forKey: .alias),
                target: id.map(Target.id) ?? predicate.map(Target.matching),
                values: container.decodeIfPresent([String: JSONValue].self, forKey: .values) ?? [:]
            )

            if id != nil, predicate != nil {
                throw wrong("a change takes \"id\" or \"where\", not both")
            }
            if kind == .insert, target != nil {
                throw wrong("an insert takes no \"id\" or \"where\"")
            }
            if kind != .insert, alias != nil {
                throw wrong("only an insert takes \"as\"")
            }
            if kind != .insert, target == nil {
                throw wrong("\(kind.rawValue) needs \"id\" or \"where\"; \"TRUEPREDICATE\" matches every object")
            }
            if kind == .update, values.isEmpty {
                throw wrong("an update needs \"set\"")
            }
            if kind == .delete, !values.isEmpty {
                throw wrong("a delete takes no \"set\"")
            }
        }

        /// Writes the step in the form ``init(from:)`` reads.
        ///
        /// - Parameter encoder: The encoder.
        /// - Throws: Whatever the encoder throws.
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: Key.self)
            try container.encode(entity, forKey: Key(kind.rawValue))
            try container.encodeIfPresent(alias, forKey: .alias)
            switch target {
            case let .id(id): try container.encode(id, forKey: .id)
            case let .matching(predicate): try container.encode(predicate, forKey: .predicate)
            case nil: break
            }
            if !values.isEmpty {
                try container.encode(values, forKey: .values)
            }
        }

        /// A key of a step's JSON object, kept open so an unknown key can be reported.
        private struct Key: CodingKey {
            /// The key's text.
            let stringValue: String
            /// Always `nil`, since a step is never an array.
            var intValue: Int? {
                nil
            }

            /// The key that names an inserted object.
            static let alias = Key("as")
            /// The key that picks one object.
            static let id = Key("id")
            /// The key that picks objects by predicate.
            static let predicate = Key("where")
            /// The key that holds the values to set.
            static let values = Key("set")
            /// Every key besides the kinds.
            static let details = [alias, id, predicate, values]

            /// Creates a key.
            ///
            /// - Parameter text: The key's text.
            init(_ text: String) {
                stringValue = text
            }

            /// Creates a key from its text, as decoders do.
            ///
            /// - Parameter stringValue: The key's text.
            init?(stringValue: String) {
                self.init(stringValue)
            }

            /// Refuses an array index.
            ///
            /// - Parameter intValue: The index.
            init?(intValue _: Int) {
                nil
            }
        }
    }
#endif
