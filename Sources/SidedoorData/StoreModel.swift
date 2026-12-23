#if targetEnvironment(simulator) || os(macOS)
    import CoreData
    import SidedoorWire

    /// Describes the app's model.
    extension Store {
        /// Lists the entities with their object counts.
        ///
        /// - Returns: The overview.
        /// - Throws: An error from Core Data while counting.
        func overview() async throws -> Overview {
            let context = coordinator.newContext()
            let entities = try await context.perform {
                try coordinator.managedObjectModel.entities.compactMap(\.name).sorted().map { name in
                    try Overview.Entity(
                        name: name,
                        count: context.count(for: NSFetchRequest<NSManagedObject>(entityName: name))
                    )
                }
            }
            let view = viewContext
            return await Overview(
                name: name,
                entities: entities,
                files: coordinator.persistentStores.compactMap(\.url?.path),
                viewContextMergesSaves: view?.perform { view?.automaticallyMergesChangesFromParent },
                allowing: rules?.allowing,
                blocking: rules?.blocking
            )
        }

        /// Describes one entity.
        ///
        /// - Parameter name: The entity's name.
        /// - Returns: The description.
        /// - Throws: ``Refusal`` when the model has no such entity.
        func detail(_ name: String) throws -> EntityDetail {
            let entity = try coordinator.managedObjectModel.entity(named: name)
            return EntityDetail(
                name: name,
                isAbstract: entity.isAbstract,
                subentities: entity.subentitiesByName.keys.sorted(),
                attributes: entity.attributesByName.values.sorted { $0.name < $1.name }.map { attribute in
                    EntityDetail.Attribute(
                        name: attribute.name,
                        type: attribute.typeName,
                        isOptional: attribute.isOptional,
                        defaultValue: attribute.defaultValue.map(attribute.json)
                    )
                },
                relationships: entity.relationshipsByName.values.sorted { $0.name < $1.name }.map { relationship in
                    EntityDetail.Relationship(
                        name: relationship.name,
                        destination: relationship.destinationEntity?.name ?? "",
                        isToMany: relationship.isToMany,
                        isOptional: relationship.isOptional,
                        inverse: relationship.inverseRelationship?.name
                    )
                },
                uniqueness: entity.uniquenessConstraints.map { constraint in
                    constraint.map { ($0 as? NSAttributeDescription)?.name ?? "\($0)" }
                }
            )
        }
    }

    extension NSManagedObjectModel {
        /// Finds an entity by name.
        ///
        /// - Parameter name: The entity's name.
        /// - Returns: The entity.
        /// - Throws: ``Refusal`` listing the entities there are.
        func entity(named name: String) throws -> NSEntityDescription {
            guard let entity = entitiesByName[name] else {
                let names = entitiesByName.keys.sorted().joined(separator: ", ")
                throw Refusal("the model has no entity \(name); the entities are \(names)")
            }
            return entity
        }
    }
#endif
