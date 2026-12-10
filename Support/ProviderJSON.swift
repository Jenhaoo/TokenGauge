import Foundation

enum ProviderBody {
    static func json(_ object: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: object)) ?? Data("{}".utf8)
    }

    static func form(_ pairs: [(String, String)]) -> Data {
        var components = URLComponents()
        components.queryItems = pairs.map { URLQueryItem(name: $0.0, value: $0.1) }
        return Data((components.percentEncodedQuery ?? "").utf8)
    }
}

enum JSONValue {
    static func double(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? Int { return Double(value) }
        if let value = value as? NSNumber { return value.doubleValue }
        if let value = value as? String, let number = Double(value) { return number }
        return nil
    }

    static func int(_ value: Any?) -> Int? {
        if let value = value as? Int { return value }
        if let value = value as? Double, value.isFinite { return Int(value) }
        if let value = value as? NSNumber { return value.intValue }
        if let value = value as? String, let number = Int(value) { return number }
        return nil
    }

    static func string(_ value: Any?) -> String? {
        guard let value = value as? String, !value.isEmpty else { return nil }
        return value
    }

    static func dictionary(_ value: Any?) -> [String: Any]? {
        value as? [String: Any]
    }

    static func array(_ value: Any?) -> [Any]? {
        value as? [Any]
    }

    /// 在嵌套字典 / 数组中找第一个命中的键。
    static func firstValue(for keys: [String], in value: Any?) -> Any? {
        if let dictionary = value as? [String: Any] {
            for key in keys {
                if let found = dictionary[key] { return found }
            }
            for nested in dictionary.values {
                if let found = firstValue(for: keys, in: nested) { return found }
            }
        }
        if let array = value as? [Any] {
            for nested in array {
                if let found = firstValue(for: keys, in: nested) { return found }
            }
        }
        return nil
    }

    /// 找到第一个包含任一给定键的对象。
    static func firstObject(containing keys: [String], in value: Any?) -> [String: Any]? {
        if let dictionary = value as? [String: Any] {
            if keys.contains(where: { dictionary[$0] != nil }) { return dictionary }
            for nested in dictionary.values {
                if let found = firstObject(containing: keys, in: nested) { return found }
            }
        }
        if let array = value as? [Any] {
            for nested in array {
                if let found = firstObject(containing: keys, in: nested) { return found }
            }
        }
        return nil
    }
}
