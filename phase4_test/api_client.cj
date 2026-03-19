package phase4_test

import std.collection.*

/**
 * Telegram Bot API 客户端
 * 纯仓颉版本，用于编译验证
 */
public class ApiClient {
    // Bot Token
    private var botToken: String = ""
    
    // HTTP 客户端
    private var httpClient: HttpClient
    
    // Telegram Bot API 基础 URL
    private static let API_BASE_URL: String = "https://api.telegram.org"
    
    // 单例实例
    private static var _instance: Option<ApiClient> = None<ApiClient>
    
    /**
     * 构造函数
     */
    public init() {
        this.httpClient = HttpClient.getInstance()
        let _ = this.httpClient.setMockMode(true)
    }
    
    /**
     * 获取单例实例
     */
    public static func getInstance(): ApiClient {
        if (ApiClient._instance.isNone()) {
            ApiClient._instance = Some(ApiClient())
        }
        return ApiClient._instance.getOrThrow()
    }
    
    /**
     * 设置 Bot Token
     */
    public func setBotToken(token: String): ApiClient {
        this.botToken = token
        let _ = this.httpClient.setBaseUrl(ApiClient.API_BASE_URL + "/bot" + token)
        return this
    }
    
    /**
     * 获取 Bot Token
     */
    public func getBotToken(): String {
        return this.botToken
    }
    
    /**
     * 启用/禁用 Mock 模式
     */
    public func setMockMode(enabled: Bool): ApiClient {
        let _ = this.httpClient.setMockMode(enabled)
        return this
    }
    
    // ==================== 认证相关 API ====================
    
    /**
     * 发送验证码
     */
    public func sendVerificationCode(phoneNumber: String): ApiResult<AuthCodeResult> {
        let body = JsonObject()
        body.setString("phone_number", phoneNumber)
        
        let response = this.httpClient.post("/auth/sendCode", JsonParser.stringify(body))
        return this.parseResponse(response, { json: JsonObject =>
            let result = AuthCodeResult()
            result.phoneCodeHash = json.getString("phone_code_hash")
            result.timeout = Int32(json.getInt("timeout"))
            return result
        })
    }
    
    /**
     * 验证验证码
     */
    public func verifyCode(phoneNumber: String, phoneCodeHash: String, code: String): ApiResult<AuthResult> {
        let body = JsonObject()
        body.setString("phone_number", phoneNumber)
        body.setString("phone_code_hash", phoneCodeHash)
        body.setString("code", code)
        
        let response = this.httpClient.post("/auth/verifyCode", JsonParser.stringify(body))
        return this.parseResponse(response, { json: JsonObject =>
            let result = AuthResult()
            let userJson = json.getObject("user")
            result.userId = userJson.getInt("id")
            result.firstName = userJson.getString("first_name")
            result.lastName = userJson.getString("last_name")
            result.phoneNumber = userJson.getString("phone")
            return result
        })
    }
    
    // ==================== 消息相关 API ====================
    
    /**
     * 发送消息
     */
    public func sendMessage(chatId: Int64, text: String): ApiResult<MessageResult> {
        let body = JsonObject()
        body.setInt("chat_id", chatId)
        body.setString("text", text)
        
        let response = this.httpClient.post("/sendMessage", JsonParser.stringify(body))
        return this.parseResponse(response, { json: JsonObject =>
            let result = MessageResult()
            result.messageId = json.getInt("message_id")
            result.date = json.getInt("date")
            result.text = json.getString("text")
            return result
        })
    }
    
    /**
     * 获取聊天列表
     */
    public func getChats(): ApiResult<ArrayList<ChatResult>> {
        let response = this.httpClient.get("/chats")
        return this.parseArrayResponse(response, { json: JsonObject =>
            let result = ChatResult()
            result.id = json.getInt("id")
            result.name = json.getString("name")
            result.lastMessage = json.getString("last_message")
            result.time = json.getString("time")
            result.unreadCount = json.getInt("unread_count")
            return result
        })
    }
    
    // ==================== 内部方法 ====================
    
    /**
     * 解析 API 响应（单个对象）
     */
    private func parseResponse<T>(response: HttpResult, parser: (JsonObject) -> T): ApiResult<T> {
        let result = ApiResult<T>()
        
        if (!response.success) {
            result.ok = false
            result.errorCode = response.statusCode
            result.description = response.errorMessage
            return result
        }
        
        let json = JsonParser.parseObject(response.body)
        result.ok = json.getBool("ok")
        
        if (result.ok && json.has("result")) {
            let resultJson = json.getObject("result")
            result.result = Some(parser(resultJson))
        } else {
            result.errorCode = Int32(json.getInt("error_code"))
            result.description = json.getString("description")
        }
        
        return result
    }
    
    /**
     * 解析 API 响应（数组）
     */
    private func parseArrayResponse<T>(response: HttpResult, parser: (JsonObject) -> T): ApiResult<ArrayList<T>> {
        let result = ApiResult<ArrayList<T>>()
        
        if (!response.success) {
            result.ok = false
            result.errorCode = response.statusCode
            result.description = response.errorMessage
            return result
        }
        
        let json = JsonParser.parseObject(response.body)
        result.ok = json.getBool("ok")
        
        if (result.ok && json.has("result")) {
            let resultArray = json.getArray("result")
            var items = ArrayList<T>()
            
            for (obj in resultArray.getObjects()) {
                items.add(parser(obj))
            }
            
            result.result = Some(items)
        } else {
            result.errorCode = Int32(json.getInt("error_code"))
            result.description = json.getString("description")
        }
        
        return result
    }
}

// ==================== API 响应模型 ====================

/**
 * 通用 API 响应包装
 */
public class ApiResult<T> {
    public var ok: Bool = false
    public var result: Option<T> = None<T>
    public var errorCode: Int32 = 0
    public var description: String = ""
    
    public func hasResult(): Bool {
        return this.ok && this.result.isSome()
    }
    
    public func getResult(): T {
        return this.result.getOrThrow()
    }
}

/**
 * 认证验证码结果
 */
public class AuthCodeResult {
    public var phoneCodeHash: String = ""
    public var timeout: Int32 = 60
}

/**
 * 认证结果
 */
public class AuthResult {
    public var userId: Int64 = 0
    public var firstName: String = ""
    public var lastName: String = ""
    public var phoneNumber: String = ""
    public var isNewUser: Bool = false
}

/**
 * 消息结果
 */
public class MessageResult {
    public var messageId: Int64 = 0
    public var chatId: Int64 = 0
    public var fromId: Int64 = 0
    public var fromName: String = ""
    public var date: Int64 = 0
    public var text: String = ""
    public var time: String = ""
    public var isSent: Bool = false
}

/**
 * 聊天结果
 */
public class ChatResult {
    public var id: Int64 = 0
    public var name: String = ""
    public var lastMessage: String = ""
    public var time: String = ""
    public var unreadCount: Int64 = 0
    public var avatarUrl: String = ""
}
