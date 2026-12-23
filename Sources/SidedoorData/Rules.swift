#if targetEnvironment(simulator) || os(macOS)
    import CoreData
    import SidedoorCatch
    import SidedoorWire

    /// Which objects an apply may write, checked on everything a save would write rather than on what was asked.
    ///
    /// An object has to match its entity's rule as stored before the apply and as the apply leaves the object.
    /// The first keeps an apply from changing an object until the object matches; the second keeps an apply from
    /// moving an object out of the rule's reach. A block is the reverse, and beats a rule that allows the object:
    /// an object that matches at either time can't be written.
    struct Rules: Sendable {
        /// Which objects may be written: a predicate for each entity, by name, or `nil` for all objects.
        let allowing: [String: String]?
        /// Which objects may not be written, whatever `allowing` says, or `nil` for none.
        let blocking: [String: String]?

        /// Creates rules, or `nil` when neither kind is given, so nothing is limited.
        ///
        /// - Parameters:
        ///   - allowing: Which objects may be written, or `nil` for all.
        ///   - blocking: Which objects may not be written, or `nil` for none.
        init?(allowing: [String: String]?, blocking: [String: String]?) {
            guard allowing != nil || blocking != nil else { return nil }
            self.allowing = allowing
            self.blocking = blocking
        }

        /// Readies a context, so that every write the save would make is there to check.
        ///
        /// - Parameter context: The context, before any change.
        /// - Returns: A function that puts the context's own settings back.
        func ready(_ context: NSManagedObjectContext) -> () -> Void {
            let policy = context.mergePolicy
            let propagates = context.propagatesDeletesAtEndOfEvent
            // A merging policy could settle a clash over a unique value by overwriting an object no rule allows.
            context.mergePolicy = NSMergePolicy.error
            // Otherwise the save itself would cascade deletes, after the check.
            context.propagatesDeletesAtEndOfEvent = true
            return {
                context.mergePolicy = policy
                context.propagatesDeletesAtEndOfEvent = propagates
            }
        }

        /// Checks every unsaved change in a context.
        ///
        /// - Parameters:
        ///   - context: The context, after every change and before the save.
        ///   - model: The app's model.
        /// - Throws: ``Refusal`` naming an object the rules leave out, or a rule that doesn't work.
        func check(_ context: NSManagedObjectContext, model: NSManagedObjectModel) throws {
            // Until now, a cascading delete or a cleared link may not have reached the other objects.
            context.processPendingChanges()
            let allowing = try allowing.map { try Rule.parse($0, model: model) }
            let blocking = try Rule.parse(blocking ?? [:], model: model)
            let writes: [(Change.Kind, Set<NSManagedObject>)] = [
                (.delete, context.deletedObjects),
                (.update, context.updatedObjects.filter(\.isWritten)),
                (.insert, context.insertedObjects)
            ]
            for (kind, objects) in writes {
                // Sets have no order of their own, and the same apply should always get the same refusal.
                let groups = Dictionary(grouping: objects, by: \.entity)
                    .sorted { $0.key.name ?? "" < $1.key.name ?? "" }
                for (entity, objects) in groups {
                    let write = Write(kind: kind, entity: entity, objects: objects, context: context)
                    try allowing.map(write.check(allowing:))
                    try write.check(blocking: blocking)
                }
            }
        }
    }

    /// The objects of one entity that a save would insert, update or delete.
    private struct Write {
        /// What the save would do to the objects.
        let kind: Change.Kind
        /// The objects' own entity.
        let entity: NSEntityDescription
        /// The objects.
        let objects: [NSManagedObject]
        /// The objects' context.
        let context: NSManagedObjectContext

        /// Refuses the write unless a rule allows every object.
        ///
        /// - Parameter rules: The rules, of which the closest to the entity decides.
        /// - Throws: ``Refusal`` naming an object the rule leaves out, or a rule that doesn't work.
        func check(allowing rules: [Rule]) throws {
            guard let rule = rules.closest(to: entity) else {
                let allowed = rules.isEmpty ? "nothing" : rules.map(\.name).joined(separator: ", ")
                throw Refusal(
                    "the apply would \(kind.rawValue) \(objects.firstLabel ?? "an object"), and no rule in the app "
                        + "allows writing \(entity.name ?? ""); the rules allow \(allowed)"
                )
            }
            if let label = try before(rule, matching: false) {
                throw Refusal(
                    "the apply would \(kind.rawValue) \(label), which the app's rule for \(rule.name) leaves out: "
                        + "\(rule.predicate)"
                )
            }
            if let label = try after(rule, matching: false) {
                throw Refusal(
                    "the apply would leave \(label) outside the app's rule for \(rule.name): \(rule.predicate)"
                )
            }
        }

        /// Refuses the write when a rule blocks any object.
        ///
        /// - Parameter rules: The rules, of which every one that covers the entity counts.
        /// - Throws: ``Refusal`` naming an object a rule blocks, or a rule that doesn't work.
        func check(blocking rules: [Rule]) throws {
            for rule in rules where rule.covers(entity) {
                if let label = try before(rule, matching: true) {
                    throw Refusal(
                        "the apply would \(kind.rawValue) \(label), which the app blocks with the rule for "
                            + "\(rule.name): \(rule.predicate)"
                    )
                }
                if let label = try after(rule, matching: true) {
                    throw Refusal(
                        "the apply would leave \(label) as the app blocks with the rule for \(rule.name): "
                            + "\(rule.predicate)"
                    )
                }
            }
        }

        /// Looks for an object that does or doesn't match a rule as the store has the object now.
        ///
        /// - Parameters:
        ///   - rule: The rule.
        ///   - matching: Whether to look for a match or for the lack of one.
        /// - Returns: The object's label, or `nil` when there is no such object, as for an insert.
        /// - Throws: ``Refusal`` when the rule can't be evaluated.
        private func before(_ rule: Rule, matching: Bool) throws -> String? {
            guard kind != .insert, let stored = context.persistentStoreCoordinator?.newContext() else { return nil }
            // A new context has the stored values. Asking the store to run the rule would be quicker, but SQLite
            // matches an empty value with neither `x == 7` nor `x != 7`, so a block could miss an object.
            let ids = objects.map(\.objectID)
            let name = entity.name ?? ""
            let matches = try stored.performAndWait {
                let request = NSFetchRequest<NSManagedObject>(entityName: name)
                request.predicate = NSPredicate(format: "SELF IN %@", ids)
                request.returnsObjectsAsFaults = false
                return try Set(stored.fetch(request).filter { try rule.matches($0) }.map(\.objectID))
            }
            return objects.filter { matches.contains($0.objectID) == matching }.firstLabel
        }

        /// Looks for an object that does or doesn't match a rule as the save would leave the object.
        ///
        /// - Parameters:
        ///   - rule: The rule.
        ///   - matching: Whether to look for a match or for the lack of one.
        /// - Returns: The object's label, or `nil` when there is no such object, as for a delete.
        /// - Throws: ``Refusal`` when the rule can't be evaluated.
        private func after(_ rule: Rule, matching: Bool) throws -> String? {
            guard kind != .delete else { return nil }
            return try objects.filter { try rule.matches($0) == matching }.firstLabel
        }
    }

    /// One rule, ready to run.
    ///
    /// The type is safe to send because nothing changes a predicate once the predicate is parsed.
    private struct Rule: @unchecked Sendable {
        /// What the app writes in place of an entity's name to cover every entity.
        static let everything = "*"

        /// The name of the entity the rule covers along with subentities, or ``everything``.
        let name: String
        /// The rule.
        let predicate: NSPredicate

        /// Reads rules, in the order of their names.
        ///
        /// - Parameters:
        ///   - rules: A predicate for each entity, by name.
        ///   - model: The app's model.
        /// - Returns: The rules.
        /// - Throws: ``Refusal`` for an entity the model lacks or a predicate that doesn't parse.
        static func parse(_ rules: [String: String], model: NSManagedObjectModel) throws -> [Rule] {
            try rules.sorted { $0.key < $1.key }.map { name, text in
                do {
                    if name != everything {
                        _ = try model.entity(named: name)
                    }
                    var error: NSError?
                    guard let predicate = SDRParsePredicate(text, &error) else {
                        throw error ?? Refusal("\(text) didn't parse")
                    }
                    return Rule(name: name, predicate: predicate)
                } catch {
                    throw Refusal("the app's rule for \(name) doesn't work: \(Refusal(error).message)")
                }
            }
        }

        /// Says whether an object matches, going by the values in the object's context.
        ///
        /// - Parameter object: The object.
        /// - Returns: Whether the object matches.
        /// - Throws: ``Refusal`` when the rule can't be evaluated, as when the object has no such key.
        func matches(_ object: NSManagedObject) throws -> Bool {
            var error: NSError?
            let matches = SDRMatches(predicate, object, &error)
            if let error {
                throw Refusal(
                    "the app's rule for \(name) doesn't work on \(object.entity.name ?? ""), so nothing can be "
                        + "written there: \(error.localizedDescription)"
                )
            }
            return matches
        }

        /// Says whether the rule covers an entity.
        ///
        /// - Parameter entity: The entity.
        /// - Returns: Whether the rule names the entity, a parent of the entity, or everything.
        func covers(_ entity: NSEntityDescription) -> Bool {
            entity.ruleNames.contains(name)
        }
    }

    private extension [Rule] {
        /// Finds the one rule that decides for an entity.
        ///
        /// - Parameter entity: The entity.
        /// - Returns: The entity's own rule, or else the nearest parent's, or else the one for everything.
        func closest(to entity: NSEntityDescription) -> Rule? {
            entity.ruleNames.lazy.compactMap { name in first { $0.name == name } }.first
        }
    }

    private extension NSEntityDescription {
        /// The names a rule can cover the entity by, closest first.
        var ruleNames: [String] {
            sequence(first: self, next: \.superentity).compactMap(\.name) + [Rule.everything]
        }
    }

    private extension [NSManagedObject] {
        /// The label that sorts first, so a refusal always names the same object, or `nil` when there are none.
        var firstLabel: String? {
            map(\.label).min()
        }
    }

    private extension NSManagedObject {
        /// The object as a refusal names it.
        var label: String {
            isInserted ? "a new \(entity.name ?? "")" : "\(entity.name ?? "") \(objectID.uriRepresentation())"
        }

        /// Whether the object's own data changed, and not only what points to the object.
        ///
        /// Giving a task a list also changes the list's `tasks`, but the store keeps that link with the task. An
        /// ordered relationship counts, since the order belongs to the object that holds the relationship.
        var isWritten: Bool {
            changedValues().keys.contains { key in
                guard let relationship = entity.relationshipsByName[key], relationship.isToMany,
                      !relationship.isOrdered, let inverse = relationship.inverseRelationship
                else {
                    return true
                }
                return inverse.isToMany
            }
        }
    }
#endif
