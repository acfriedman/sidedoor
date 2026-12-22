import Foundation
import SidedoorWire

/// Reads the JSON that `apply` takes.
public enum ChangeFile {
    /// Reads one change or an array of changes.
    ///
    /// - Parameter data: The JSON.
    /// - Returns: The changes, in order.
    /// - Throws: ``Client/Failure`` that says which change is wrong and why.
    public static func changes(in data: Data) throws -> [Change] {
        let decoder = JSONDecoder()
        do {
            // A lone object is one change, so a quick edit needs no brackets.
            let first = data.first { !" \n\r\t".utf8.contains($0) }
            if first == UInt8(ascii: "{") {
                return try [decoder.decode(Change.self, from: data)]
            }
            return try decoder.decode([Change].self, from: data)
        } catch let error as DecodingError {
            throw Client.Failure(message: reason(error))
        }
    }

    /// Words a decoding error, led by the number of the change at fault.
    ///
    /// - Parameter error: The error.
    /// - Returns: Such as `change 2: a delete takes no "set"`.
    private static func reason(_ error: DecodingError) -> String {
        let context: DecodingError.Context
        switch error {
        case let .dataCorrupted(found), let .keyNotFound(_, found), let .typeMismatch(_, found),
             let .valueNotFound(_, found):
            context = found
        @unknown default: return "\(error)"
        }
        guard let index = context.codingPath.first?.intValue else { return context.debugDescription }
        let keys = context.codingPath.dropFirst().map(\.stringValue)
        return "change \(index + 1)\(keys.map { ".\($0)" }.joined()): \(context.debugDescription)"
    }
}
