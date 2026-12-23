#if targetEnvironment(simulator) || os(macOS)
    import CoreData

    /// Why a command can't be carried out, worded for whoever typed the command.
    struct Refusal: Error, Hashable {
        /// The reason.
        var message: String

        /// Creates a refusal.
        ///
        /// - Parameter message: The reason.
        init(_ message: String) {
            self.message = message
        }

        /// Rewords an error, spelling out each object and property a failed save complains about.
        ///
        /// - Parameter error: The error.
        init(_ error: any Error) {
            if let refusal = error as? Refusal {
                self = refusal
                return
            }
            let error = error as NSError
            if let clashes = error.userInfo[NSPersistentStoreSaveConflictsErrorKey] as? [NSConstraintConflict] {
                message = clashes.map(Self.reason).joined(separator: "\n")
                return
            }
            // The value of Core Data's `NSDetailedErrorsKey`, spelled out because Foundation exports a constant of the
            // same name with another value, and an app that links Foundation first gets that one.
            let details = error.userInfo["NSDetailedErrors"] as? [NSError] ?? [error]
            message = details.map(Self.reason).joined(separator: "\n")
        }

        /// Words a clash over values that have to be unique.
        ///
        /// - Parameter clash: The clash.
        /// - Returns: Such as `another Task already has key 5`.
        private static func reason(_ clash: NSConstraintConflict) -> String {
            let entity = (clash.databaseObject ?? clash.conflictingObjects.first)?.entity.name ?? "object"
            let values = clash.constraintValues.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }
            return "another \(entity) already has \(values.joined(separator: " and "))"
        }

        /// One error's reason, led by the property the error is about when there is one.
        ///
        /// - Parameter error: The error.
        /// - Returns: Such as `Task.title: title is a required value.`
        private static func reason(_ error: NSError) -> String {
            guard let object = error.userInfo[NSValidationObjectErrorKey] as? NSManagedObject else {
                // An error without wording of its own describes itself only by a code, so the code leads.
                return error.userInfo[NSLocalizedDescriptionKey] as? String
                    ?? "\(error.domain) \(error.code): \(error.localizedDescription)"
            }
            let key = (error.userInfo[NSValidationKeyErrorKey] as? String).map { ".\($0)" } ?? ""
            return "\(object.entity.name ?? "object")\(key): \(error.localizedDescription)"
        }
    }
#endif
