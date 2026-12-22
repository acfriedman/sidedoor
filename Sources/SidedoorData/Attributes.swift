#if targetEnvironment(simulator) || os(macOS)
    import CoreData
    import SidedoorWire

    /// Turns an attribute's values into JSON and back, by the type the model gives the attribute.
    extension NSAttributeDescription {
        /// Writes a stored value as JSON.
        ///
        /// - Parameter value: The value, or `nil` when the attribute is empty.
        /// - Returns: The JSON value; a type JSON has no form for comes out as a bracketed description.
        func json(_ value: Any?) -> JSONValue {
            switch value {
            case nil, is NSNull: .null
            case let value as String: .string(value)
            case let value as Date: .string(Self.dates.format(value))
            case let value as UUID: .string(value.uuidString)
            case let value as URL: .string(value.absoluteString)
            case let value as Data where attributeType == .binaryDataAttributeType: .string(value.base64EncodedString())
            case let value as NSDecimalNumber: .string(value.stringValue)
            case let value as NSNumber: json(number: value)
            case let value?: .string("<\(Swift.type(of: value))>")
            }
        }

        /// Writes a number by the attribute's type, since Core Data hands back booleans as numbers too.
        ///
        /// - Parameter number: The number.
        /// - Returns: A boolean, an integer or a number.
        private func json(number: NSNumber) -> JSONValue {
            switch attributeType {
            case .booleanAttributeType: .bool(number.boolValue)
            case .doubleAttributeType, .floatAttributeType:
                // JSON has no infinity or NaN, and one such value would otherwise spoil the whole reply.
                if number.doubleValue.isFinite {
                    .number(number.doubleValue)
                } else {
                    .string(number.stringValue)
                }
            default: .integer(number.int64Value)
            }
        }

        /// Reads a JSON value as the attribute's type.
        ///
        /// - Parameter json: The JSON value.
        /// - Returns: The value to store, or `nil` to empty the attribute.
        /// - Throws: ``Refusal`` that says what the attribute takes.
        func value(_ json: JSONValue) throws -> Any? {
            if json == .null {
                return nil
            }
            let (value, takes) = parsed(json)
            guard let value else {
                throw Refusal("\(entity.name ?? "").\(name) takes \(takes), not \(json)")
            }
            return value
        }

        /// Reads a JSON value as the attribute's type, alongside what the type takes.
        ///
        /// - Parameter json: The JSON value.
        /// - Returns: The value, or `nil` when the JSON value doesn't fit, and the wording for a message.
        private func parsed(_ json: JSONValue) -> (value: Any?, takes: String) {
            switch attributeType {
            case .integer16AttributeType: (json.integer.flatMap(Int16.init(exactly:)), "a 16-bit integer")
            case .integer32AttributeType: (json.integer.flatMap(Int32.init(exactly:)), "a 32-bit integer")
            case .integer64AttributeType: (json.integer, "an integer")
            case .doubleAttributeType: (json.double, "a number")
            case .floatAttributeType: (json.double.map { Float($0) }, "a number")
            case .decimalAttributeType: (json.decimal, "a number, or a string such as \"12.50\" to keep every digit")
            case .booleanAttributeType: (json.bool, "true or false")
            case .stringAttributeType: (json.string, "a string")
            case .dateAttributeType: (json.string.flatMap(Self.date), "a date such as \"2026-01-31T09:00:00Z\"")
            case .UUIDAttributeType: (json.string.flatMap(UUID.init(uuidString:)), "a UUID string")
            case .URIAttributeType: (json.string.flatMap(URL.init(string:)), "a URL string")
            case .binaryDataAttributeType: (json.string.flatMap { Data(base64Encoded: $0) }, "a base64 string")
            default: (nil, "a type that JSON has no form for (\(typeName))")
            }
        }

        /// Reads a date with or without fractions of a second.
        ///
        /// - Parameter text: The date, in ISO 8601.
        /// - Returns: The date, or `nil` when the text isn't one.
        private static func date(_ text: String) -> Date? {
            (try? dates.parse(text)) ?? (try? Date.ISO8601FormatStyle().parse(text))
        }

        /// The type's name in descriptions and messages.
        var typeName: String {
            switch attributeType {
            case .integer16AttributeType: "integer16"
            case .integer32AttributeType: "integer32"
            case .integer64AttributeType: "integer64"
            case .decimalAttributeType: "decimal"
            case .doubleAttributeType: "double"
            case .floatAttributeType: "float"
            case .stringAttributeType: "string"
            case .booleanAttributeType: "boolean"
            case .dateAttributeType: "date"
            case .binaryDataAttributeType: "binary"
            case .UUIDAttributeType: "uuid"
            case .URIAttributeType: "uri"
            case .transformableAttributeType: "transformable"
            default: "unsupported"
            }
        }

        /// How dates are written: ISO 8601 in UTC, to the millisecond.
        private static let dates = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    }

    /// The value as each type an attribute can take, or `nil` when the JSON value is something else.
    private extension JSONValue {
        /// The value as an integer.
        var integer: Int64? {
            if case let .integer(value) = self {
                value
            } else {
                nil
            }
        }

        /// The value as a floating-point number, which an integer also is.
        var double: Double? {
            switch self {
            case let .integer(value): Double(value)
            case let .number(value): value
            default: nil
            }
        }

        /// The value as a decimal, exact when written as a string.
        var decimal: NSDecimalNumber? {
            switch self {
            case let .integer(value): NSDecimalNumber(value: value)
            case let .number(value): Decimal(string: "\(value)").map { NSDecimalNumber(decimal: $0) }
            case let .string(value):
                // `Decimal(string:)` reads a leading number and ignores what follows, so check all of the text.
                value.range(of: #"^[+-]?[0-9]+(\.[0-9]+)?$"#, options: .regularExpression)
                    .map { _ in NSDecimalNumber(string: value) }
            default: nil
            }
        }

        /// The value as a boolean.
        var bool: Bool? {
            if case let .bool(value) = self {
                value
            } else {
                nil
            }
        }

        /// The value as a string.
        var string: String? {
            if case let .string(value) = self {
                value
            } else {
                nil
            }
        }
    }
#endif
