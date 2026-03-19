package phase4_test

import std.collection.*

/**
 * HTTP 客户端封装
 * 纯仓颉版本，用于编译验证
 */
public class HttpClient {
    // 基础 URL
    private var baseUrl: String = ""
    
    // 默认超时时间（毫秒）
    private var defaultTimeout: Int64 = 30000
    
    // 默认请求头
    private var defaultHeaders: ArrayList<String> = ArrayList<String>()
    
    // 是否使用 Mock 模式
    private var useMock: Bool = true
    
    // 单例实例
    private static var _instance: Option<HttpClient> = None<HttpClient>
    
    /**
     * 获取单例实例
     */
    public static func getInstance(): HttpClient {
        if (HttpClient._instance.isNone()) {
            HttpClient._instance = Some(HttpClient())
        }
        return HttpClient._instance.getOrThrow()
    }
    
    /**
     * 配置基础 URL
     */
    public func setBaseUrl(url: String): HttpClient {
        this.baseUrl = url
        return this
    }
    
    /**
     * 获取基础 URL
     */
    public func getBaseUrl(): String {
        return this.baseUrl
    }
    
    /**
     * 配置默认超时时间
     */
    public func setDefaultTimeout(timeout: Int64): HttpClient {
        this.defaultTimeout = timeout
        return this
    }
    
    /**
     * 添加默认请求头
     */
    public func addDefaultHeader(name: String, value: String): HttpClient {
        this.defaultHeaders.add(name + "=" + value)
        return this
    }
    
    /**
     * 设置 Mock 模式
     */
    public func setMockMode(enabled: Bool): HttpClient {
        this.useMock = enabled
        return this
    }
    
    /**
     * 发送 GET 请求
     */
    public func get(path: String): HttpResult {
        let request = HttpRequest()
        request.url = this.buildUrl(path)
        request.method = HttpMethod.GET
        request.timeout = this.defaultTimeout
        this.applyDefaultHeaders(request)
        
        return this.execute(request)
    }
    
    /**
     * 发送 POST 请求
     */
    public func post(path: String, body: String): HttpResult {
        let request = HttpRequest()
        request.url = this.buildUrl(path)
        request.method = HttpMethod.POST
        request.body = body
        request.timeout = this.defaultTimeout
        this.applyDefaultHeaders(request)
        let _ = request.setJsonContentType()
        
        return this.execute(request)
    }
    
    /**
     * 发送 PUT 请求
     */
    public func put(path: String, body: String): HttpResult {
        let request = HttpRequest()
        request.url = this.buildUrl(path)
        request.method = HttpMethod.PUT
        request.body = body
        request.timeout = this.defaultTimeout
        this.applyDefaultHeaders(request)
        let _ = request.setJsonContentType()
        
        return this.execute(request)
    }
    
    /**
     * 发送 DELETE 请求
     */
    public func delete(path: String): HttpResult {
        let request = HttpRequest()
        request.url = this.buildUrl(path)
        request.method = HttpMethod.DELETE
        request.timeout = this.defaultTimeout
        this.applyDefaultHeaders(request)
        
        return this.execute(request)
    }
    
    /**
     * 执行请求
     */
    private func execute(request: HttpRequest): HttpResult {
        if (this.useMock) {
            return this.executeMock(request)
        }
        return this.executeReal(request)
    }
    
    /**
     * 执行 Mock 请求
     */
    private func executeMock(request: HttpRequest): HttpResult {
        return this.getDefaultMockResponse(request)
    }
    
    /**
     * 获取默认 Mock 响应
     */
    private func getDefaultMockResponse(request: HttpRequest): HttpResult {
        let url = request.url
        
        if (url.contains("/auth/sendCode")) {
            return HttpResult.ok("{\"ok\": true, \"result\": {\"phone_code_hash\": \"mock_hash_123\", \"timeout\": 60}}")
        }
        
        if (url.contains("/auth/verifyCode")) {
            return HttpResult.ok("{\"ok\": true, \"result\": {\"user\": {\"id\": 1, \"first_name\": \"Test\", \"last_name\": \"User\", \"phone\": \"+8613800138000\"}}}")
        }
        
        if (url.contains("/chats")) {
            return HttpResult.ok("{\"ok\": true, \"result\": [{\"id\": 1, \"name\": \"Alice\", \"last_message\": \"Hello\", \"time\": \"14:30\", \"unread_count\": 2}]}")
        }
        
        if (url.contains("/sendMessage")) {
            return HttpResult.ok("{\"ok\": true, \"result\": {\"message_id\": 100, \"date\": 1706970000, \"text\": \"Message sent\"}}")
        }
        
        return HttpResult.ok("{\"ok\": true, \"result\": null}")
    }
    
    /**
     * 执行真实 HTTP 请求 (预留)
     */
    private func executeReal(request: HttpRequest): HttpResult {
        return HttpResult.error("真实 HTTP 请求尚未实现", statusCode: 501)
    }
    
    /**
     * 构建完整 URL
     */
    private func buildUrl(path: String): String {
        if (path.startsWith("http://") || path.startsWith("https://")) {
            return path
        }
        
        var url = this.baseUrl
        if (!url.endsWith("/") && !path.startsWith("/")) {
            url += "/"
        }
        return url + path
    }
    
    /**
     * 应用默认请求头
     */
    private func applyDefaultHeaders(request: HttpRequest) {
        for (header in this.defaultHeaders) {
            request.headers.add(header)
        }
    }
}
