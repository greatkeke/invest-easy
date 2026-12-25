import Foundation

public enum APIError: Error, Equatable, Sendable, LocalizedError {
    case invalidURL
    case invalidResponse
    case unauthorized(message: String?)
    case http(statusCode: Int, message: String)
    case decoding(String)
    case transport(String)

    public var isUnauthorized: Bool {
        if case .unauthorized = self { return true }
        return false
    }

    public var statusCode: Int? {
        switch self {
        case .unauthorized: return 401
        case .http(let statusCode, _): return statusCode
        default: return nil
        }
    }

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "API 地址格式不正确"
        case .invalidResponse:
            return "服务器响应无效"
        case .unauthorized(let message):
            return Self.friendly(message: message, fallback: "登录已过期，请重新登录")
        case .http(let statusCode, let message):
            return Self.friendly(message: message, fallback: "请求失败 (HTTP \(statusCode))")
        case .decoding(let message):
            return "数据解析失败: \(message)"
        case .transport(let message):
            return "网络错误: \(message)"
        }
    }

    private static func friendly(message: String?, fallback: String) -> String {
        guard let message, !message.isEmpty else { return fallback }
        switch message {
        case "LOGIN_BAD_CREDENTIALS":
            return "邮箱或密码不正确"
        case "LOGIN_USER_NOT_VERIFIED":
            return "账号尚未验证"
        case "REGISTER_USER_ALREADY_EXISTS":
            return "该邮箱已注册"
        case "REGISTER_INVALID_PASSWORD":
            return "密码不符合要求"
        default:
            return message
        }
    }
}
