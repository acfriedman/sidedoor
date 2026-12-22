#if targetEnvironment(simulator) || os(macOS)
    import Foundation

    /// Any JSON value, for attribute values whose types only the app's model knows.
    public enum JSONValue: Hashable, Sendable {
        /// JSON's `null`.
        case null
        /// `true` or `false`.
        case bool(Bool)
        /// A number written without a fraction.
        case integer(Int64)
        /// Any other number.
        case number(Double)
        /// A string.
        case string(String)
        /// An array.
        case array([JSONValue])
        /// An object.
        case object([String: JSONValue])
    }

    extension JSONValue: Codable {
        /// Reads whichever JSON value comes next.
        ///
        /// - Parameter decoder: The decoder.
        /// - Throws: `DecodingError` when the value fits no case, such as a number too large to hold.
        public init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if container.decodeNil() {
                self = .null
            } else if let value = try? container.decode(Bool.self) {
                self = .bool(value)
            } else if let value = try? container.decode(Int64.self) {
                self = .integer(value)
            } else if let value = try? container.decode(Double.self) {
                self = .number(value)
            } else if let value = try? container.decode(String.self) {
                self = .string(value)
            } else if let value = try? container.decode([JSONValue].self) {
                self = .array(value)
            } else {
                self = try .object(container.decode([String: JSONValue].self))
            }
        }

        /// Writes the plain JSON value, with nothing to mark the case.
        ///
        /// - Parameter encoder: The encoder.
        /// - Throws: Whatever the encoder throws, such as for a number JSON can't hold.
        public func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            switch self {
            case .null: try container.encodeNil()
            case let .bool(value): try container.encode(value)
            case let .integer(value): try container.encode(value)
            case let .number(value): try container.encode(value)
            case let .string(value): try container.encode(value)
            case let .array(value): try container.encode(value)
            case let .object(value): try container.encode(value)
            }
        }
    }

    extension JSONValue: CustomStringConvertible {
        /// The value as compact JSON, for error messages.
        public var description: String {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            guard let data = try? encoder.encode(self) else { return "a value JSON can't hold" }
            return String(decoding: data, as: UTF8.self)
        }
    }
#endif
