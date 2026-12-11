import Foundation
import PaywallSDK

// MARK: - JSON

/// The tool's own JSON value for requests and results (the SDK's JSON type is internal in 2.0).
/// Object keys keep the order they are given in, so results read as the web SDK prints them (`status` first).
enum JSON {
    case null
    case bool(Bool)
    case number(String)
    case string(String)
    case array([JSON])
    case object([(String, JSON)])

    /// An object from literal pairs; `nil` values become `null`.
    static func obj(_ pairs: KeyValuePairs<String, (any JSONConvertible)?>) -> JSON {
        .object(pairs.map { ($0.key, $0.value?.json ?? .null) })
    }

    /// Two-space indented text.
    var pretty: String { render(indent: "") }

    private func render(indent: String) -> String {
        let inner = indent + "  "
        switch self {
        case .null:
            return "null"
        case let .bool(value):
            return value ? "true" : "false"
        case let .number(value):
            return value
        case let .string(value):
            return JSON.quote(value)
        case let .array(values):
            if values.isEmpty { return "[]" }
            let items = values.map { inner + $0.render(indent: inner) }
            return "[\n" + items.joined(separator: ",\n") + "\n" + indent + "]"
        case let .object(pairs):
            if pairs.isEmpty { return "{}" }
            let items = pairs.map { inner + JSON.quote($0.0) + ": " + $0.1.render(indent: inner) }
            return "{\n" + items.joined(separator: ",\n") + "\n" + indent + "}"
        }
    }

    private static func quote(_ text: String) -> String {
        var result = "\""
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\"": result += "\\\""
            case "\\": result += "\\\\"
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            case _ where scalar.value < 0x20: result += String(format: "\\u%04x", scalar.value)
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result + "\""
    }

    /// Parses JSON text (an HTTP body); object keys are sorted. `nil` when the text is not JSON.
    static func parse(_ text: String) -> JSON? {
        guard let data = text.data(using: .utf8),
              let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        else { return nil }
        return from(value)
    }

    private static func from(_ value: Any) -> JSON {
        switch value {
        case let dictionary as [String: Any]:
            return .object(dictionary.sorted { $0.key < $1.key }.map { ($0.key, from($0.value)) })
        case let array as [Any]:
            return .array(array.map(from))
        case let string as String:
            return .string(string)
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() { return .bool(number.boolValue) }
            return .number(number.stringValue)
        default:
            return .null
        }
    }
}

/// A value `JSON.obj` accepts.
protocol JSONConvertible {
    var json: JSON { get }
}

extension JSON: JSONConvertible {
    var json: JSON { self }
}

extension String: JSONConvertible {
    var json: JSON { .string(self) }
}

extension Bool: JSONConvertible {
    var json: JSON { .bool(self) }
}

extension Int: JSONConvertible {
    var json: JSON { .number(String(self)) }
}

extension Int64: JSONConvertible {
    var json: JSON { .number(String(self)) }
}

extension Decimal: JSONConvertible {
    var json: JSON { .number(NSDecimalNumber(decimal: self).stringValue) }
}

// MARK: - SDK results

/// SDK results as JSON, with the field names and values the web SDK prints (`status: "otp_required"`, `kind: "BANK"`).
/// Built by hand, so `cause` (kept out of `print` and `dump` by the SDK) can be shown for debugging.
enum SdkJSON {
    /// `cause` is for debugging only: never shown to payers.
    static let causeKey = "cause (yalnızca hata ayıklama)"

    static func step<S: SdkStep>(_ step: S) -> JSON {
        var pairs: [(String, JSON)] = [
            ("status", .string(step.status.wireValue)),
            ("success", .bool(step.success)),
        ]
        switch step.stepCase {
        case let .otpRequired(otp):
            pairs += [
                ("kind", .string(otp.kind.wireValue)),
                ("canResend", .bool(otp.canResend)),
                ("remainingResends", otp.remainingResends.json),
                ("lastError", otp.lastError.map { .string($0.wireValue) } ?? .null),
            ]
        case let .redirect3d(threeD):
            pairs += [("url", .string(threeD.url)), ("commit", commit(threeD.commit))]
        case let .readyToCommit(ready):
            pairs.append(("commit", commit(ready.commit)))
        case let .completed(result):
            pairs.append(("result", self.result(result)))
        case let .failed(failure):
            pairs += [
                ("code", .string(failure.code)),
                ("message", .string(failure.message)),
                ("origin", .string(failure.origin.wireValue)),
                ("retryable", .bool(failure.retryable)),
            ]
            if let cause = failure.cause { pairs.append((causeKey, self.cause(cause))) }
        case .unknown:
            break
        }
        return .object(pairs)
    }

    static func error(_ error: PaywallSdkError) -> JSON {
        var pairs: [(String, JSON)] = [
            ("name", .string("PaywallSdkError")),
            ("code", .string(error.code)),
            ("message", .string(error.message)),
            ("origin", .string(error.origin.wireValue)),
            ("retryable", .bool(error.retryable)),
        ]
        if let cause = error.cause { pairs.append((causeKey, self.cause(cause))) }
        return .object(pairs)
    }

    static func account(_ account: Account) -> JSON {
        .object([
            ("state", .string(account.state.wireValue)),
            ("cards", .array(account.cards.map(card))),
        ])
    }

    static func commit(_ commit: CommitParams) -> JSON {
        .obj([
            "sessionId": commit.sessionId,
            "masterpassPaymentId": commit.masterpassPaymentId,
            "paymentId": commit.paymentId,
            "uniqueCode": commit.uniqueCode,
            "merchantUniqueCode": commit.merchantUniqueCode,
        ])
    }

    static func product(_ product: Product) -> JSON {
        .obj([
            "productId": product.productId,
            "productName": product.productName,
            "productAmount": product.productAmount,
        ])
    }

    /// Only the fields the tool sends.
    static func customer(_ customer: Customer) -> JSON {
        var pairs: [(String, JSON)] = []
        if let value = customer.fullName { pairs.append(("fullName", .string(value))) }
        if let value = customer.phone { pairs.append(("phone", .string(value))) }
        if let value = customer.email { pairs.append(("email", .string(value))) }
        return .object(pairs)
    }

    private static func card(_ card: MasterpassCard) -> JSON {
        .obj([
            "alias": card.alias,
            "maskedNumber": card.maskedNumber,
            "bin": card.bin,
            "type": card.type,
            "isDefault": card.isDefault,
            "isExpired": card.isExpired,
        ])
    }

    private static func result(_ result: Any) -> JSON {
        switch result {
        case let added as AddedCard:
            return .obj(["alias": added.alias, "maskedNumber": added.maskedNumber])
        case is Void:
            return .null
        default:
            return .obj(["value": String(describing: result)])
        }
    }

    /// What Masterpass or Paywall answered underneath the error, or the error underneath an `UNEXPECTED_ERROR`.
    /// The SDK keeps it out of `description`; its fields are read directly.
    private static func cause(_ cause: any Error) -> JSON {
        if let cause = cause as? ErrorCause {
            return .obj(["code": cause.code, "message": cause.message, "httpStatus": cause.httpStatus])
        }
        return .obj(["type": String(reflecting: type(of: cause)), "message": cause.localizedDescription])
    }

    /// Keeps the first 6 and last 4 characters (the temp token in request logs).
    static func maskToken(_ token: String?) -> String? {
        guard let token else { return nil }
        return token.count < 8 ? "***" : String(token.prefix(6)) + "..." + String(token.suffix(4))
    }
}
