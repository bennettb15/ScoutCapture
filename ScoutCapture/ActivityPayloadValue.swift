import Foundation

/// JSON values used in activity events and the local activity cache.
enum ActivityPayloadValue: Sendable, Codable, Hashable {
    case null
    case bool(Bool)
    case integer(Int)
    case double(Double)
    case string(String)
    case object([String: ActivityPayloadValue])
    case array([ActivityPayloadValue])

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Int.self) {
            self = .integer(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode([ActivityPayloadValue].self) {
            self = .array(value)
        } else if let value = try? container.decode([String: ActivityPayloadValue].self) {
            self = .object(value)
        } else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Invalid JSON value.")
            )
        }
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case let .bool(value): try container.encode(value)
        case let .integer(value): try container.encode(value)
        case let .double(value): try container.encode(value)
        case let .string(value): try container.encode(value)
        case let .object(value): try container.encode(value)
        case let .array(value): try container.encode(value)
        }
    }
}

extension ActivityPayloadValue: ExpressibleByNilLiteral {
    init(nilLiteral: ()) { self = .null }
}

extension ActivityPayloadValue: ExpressibleByStringLiteral {
    init(stringLiteral value: String) { self = .string(value) }
}

extension ActivityPayloadValue: ExpressibleByIntegerLiteral {
    init(integerLiteral value: Int) { self = .integer(value) }
}

extension ActivityPayloadValue: ExpressibleByFloatLiteral {
    init(floatLiteral value: Double) { self = .double(value) }
}

extension ActivityPayloadValue: ExpressibleByBooleanLiteral {
    init(booleanLiteral value: Bool) { self = .bool(value) }
}

extension ActivityPayloadValue: ExpressibleByArrayLiteral {
    init(arrayLiteral elements: ActivityPayloadValue...) { self = .array(elements) }
}

extension ActivityPayloadValue: ExpressibleByDictionaryLiteral {
    init(dictionaryLiteral elements: (String, ActivityPayloadValue)...) {
        self = .object(Dictionary(uniqueKeysWithValues: elements))
    }
}
