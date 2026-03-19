package phase4_test

import std.collection.*

/**
 * HTTP 请求结果
 * 纯仓颉版本，用于编译验证
 */
public class HttpResult {
    // 请求是否成功
    public var success: Bool = false
    
    // HTTP 状态码
    public var statusCode: Int32 = 0
    
    // 响应体
    public var body: String = ""
    
    // 错误信息
    public var errorMessage: String = ""
    
    // 响应头
    public var headers: ArrayList<String> = ArrayList<String>()
    
    /**
     * 创建成功响应
     */
    public static func ok(body: String, statusCode!: Int32 = 200): HttpResult {
        let result = HttpResult()
        result.success = true
        result.statusCode = statusCode
        result.body = body
        return result
    }
    
    /**
     * 创建失败响应
     */
    public static func error(message: String, statusCode!: Int32 = 0): HttpResult {
        let result = HttpResult()
        result.success = false
        result.statusCode = statusCode
        result.errorMessage = message
        return result
    }
    
    /**
     * 检查是否是成功的 HTTP 状态码 (2xx)
     */
    public func isHttpSuccess(): Bool {
        return this.statusCode >= 200 && this.statusCode < 300
    }
    
    /**
     * 获取响应头
     */
    public func getHeader(name: String): String {
        let lowerName = name.toAsciiLower()
        for (header in this.headers) {
            if (header.toAsciiLower().startsWith(lowerName + "=")) {
                let idx = header.indexOf("=")
                if (idx.isSome()) {
                    return header[(idx.getOrThrow() + 1)..]
                }
            }
        }
        return ""
    }
}

/**
 * HTTP 请求方法枚举
 */
public enum HttpMethod {
    | GET
    | POST
    | PUT
    | DELETE
    | PATCH
    
    public func toString(): String {
        match (this) {
            case GET => "GET"
            case POST => "POST"
            case PUT => "PUT"
            case DELETE => "DELETE"
            case PATCH => "PATCH"
        }
    }
}

/**
 * HTTP 请求配置
 */
public class HttpRequest {
    // 请求 URL
    public var url: String = ""
    
    // 请求方法
    public var method: HttpMethod = HttpMethod.GET
    
    // 请求头
    public var headers: ArrayList<String> = ArrayList<String>()
    
    // 请求体
    public var body: String = ""
    
    // 超时时间（毫秒）
    public var timeout: Int64 = 30000
    
    /**
     * 添加请求头
     */
    public func addHeader(name: String, value: String): HttpRequest {
        this.headers.add(name + "=" + value)
        return this
    }
    
    /**
     * 设置 Content-Type
     */
    public func setContentType(contentType: String): HttpRequest {
        return this.addHeader("Content-Type", contentType)
    }
    
    /**
     * 设置 JSON Content-Type
     */
    public func setJsonContentType(): HttpRequest {
        return this.setContentType("application/json")
    }
    
    /**
     * 设置请求体
     */
    public func setBody(body: String): HttpRequest {
        this.body = body
        return this
    }
}
