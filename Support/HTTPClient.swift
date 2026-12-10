import Foundation

struct HTTPResponse: Sendable {
    let data: Data
    let statusCode: Int
    let headers: [String: String]

    var text: String {
        String(decoding: data, as: UTF8.self)
    }

    var jsonObject: Any? {
        try? JSONSerialization.jsonObject(with: data)
    }
}

enum HTTPClient {
    static func get(
        _ url: URL,
        headers: [String: String] = [:],
        timeout: TimeInterval = 20
    ) async throws -> HTTPResponse {
        try await send(url, method: "GET", headers: headers, body: nil, timeout: timeout)
    }

    static func post(
        _ url: URL,
        headers: [String: String] = [:],
        body: Data?,
        timeout: TimeInterval = 20
    ) async throws -> HTTPResponse {
        try await send(url, method: "POST", headers: headers, body: body, timeout: timeout)
    }

    static func send(
        _ url: URL,
        method: String,
        headers: [String: String],
        body: Data?,
        timeout: TimeInterval
    ) async throws -> HTTPResponse {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = method
        request.httpBody = body
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw UsageError(.network, String(localized: "服务器返回了无法识别的响应"))
            }
            var normalized: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                if let key = key as? String, let value = value as? String {
                    normalized[key.lowercased()] = value
                }
            }
            return HTTPResponse(data: data, statusCode: http.statusCode, headers: normalized)
        } catch let error as UsageError {
            throw error
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost, .timedOut:
                throw UsageError(.network, String(localized: "网络不可用或请求超时，请稍后重试"))
            default:
                throw UsageError(.network, String(localized: "网络请求失败（\(error.code.rawValue)）"))
            }
        } catch {
            throw UsageError(.network, String(localized: "网络请求失败"))
        }
    }

    /// 供应商通用的状态码翻译，具体提示由适配器按需覆盖。
    static func ensureSuccess(_ response: HTTPResponse, provider: ProviderID) throws {
        if (200..<300).contains(response.statusCode) { return }
        switch response.statusCode {
        case 401, 403:
            throw UsageError(.invalidCredential, String(localized: "\(provider.displayName) 拒绝了当前凭证，请重新导入"))
        case 429:
            let retry = response.headers["retry-after"].flatMap(Int.init)
            let suffix = retry.map { String(localized: "，约 \(max(1, $0 / 60)) 分钟后可重试") } ?? ""
            throw UsageError(.rateLimited, String(localized: "请求过于频繁\(suffix)"))
        case 500...599:
            throw UsageError(.unavailable, String(localized: "\(provider.displayName) 服务暂时不可用（HTTP \(response.statusCode)）"))
        default:
            throw UsageError(.unavailable, String(localized: "请求失败（HTTP \(response.statusCode)）"))
        }
    }

    static func jsonObject(_ response: HTTPResponse, provider: ProviderID) throws -> [String: Any] {
        guard let object = response.jsonObject as? [String: Any] else {
            throw UsageError(.parsing, String(localized: "\(provider.displayName) 返回了无法解析的数据"))
        }
        return object
    }
}

enum DateParsing {
    static func iso8601(_ value: Any?) -> Date? {
        if let date = value as? Date { return date }
        guard let string = value as? String, !string.isEmpty else { return nil }
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: string) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: string)
    }

    /// 兼容秒、毫秒时间戳与 ISO 字符串。
    static func epoch(_ value: Any?) -> Date? {
        if let number = value as? Double, number.isFinite, number > 0 {
            return Date(timeIntervalSince1970: number > 10_000_000_000 ? number / 1000 : number)
        }
        if let number = value as? Int, number > 0 {
            return Date(timeIntervalSince1970: number > 10_000_000_000 ? Double(number) / 1000 : Double(number))
        }
        if let string = value as? String {
            if let number = Double(string), number > 0 {
                return Date(timeIntervalSince1970: number > 10_000_000_000 ? number / 1000 : number)
            }
            return iso8601(string)
        }
        return nil
    }
}
