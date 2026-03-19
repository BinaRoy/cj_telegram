package ohos_app_cangjie_entry.services

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import std.collection.*

/**
 * Telegram API 客户端（业务层封装）
 * 对应 iOS TelegramCore/Sources/Network/ 模块
 * 
 * Phase 4.2 更新：
 * - 整合 TelegramBotApi 实现真实 API 调用
 * - 支持 Mock/Real 模式切换
 * - 保持向后兼容的接口
 * 
 * 使用方式：
 * ```cangjie
 * let api = ApiClient.getInstance()
 * 
 * // Mock 模式（默认）
 * api.setMockMode(true)
 * 
 * // 真实模式
 * api.setMockMode(false)
 * api.setBotToken("your_bot_token")
 * 
 * let result = api.sendMessage(chatId: 12345, text: "Hello!")
 * ```
 */
public class ApiClient {
    // Bot API 配置
    private var config: BotApiConfig
    
    // HTTP 客户端（用于 Mock 模式）
    private var httpClient: HttpClient
    
    // Telegram Bot API（用于真实模式）
    private var botApi: TelegramBotApi
    
    // 是否使用 Mock 模式
    // Phase 4.2: 默认开启真实交互模式
    private var useMock: Bool = false
    
    // 单例实例
    private static var _instance: Option<ApiClient> = None<ApiClient>
    
    /**
     * 构造函数
     */
    public init() {
        this.config = BotApiConfig.getInstance()
        this.httpClient = HttpClient.getInstance()
        this.botApi = TelegramBotApi.getInstance()
        // Phase 4.2: 默认使用真实交互模式
        this.httpClient.setMockMode(false)
        // 设置 API 基础 URL（使用已配置的 Bot Token）
        this.httpClient.setBaseUrl(this.config.getApiUrl())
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
        this.config.setBotToken(token)
        this.httpClient.setBaseUrl(this.config.getApiUrl())
        return this
    }
    
    /**
     * 获取 Bot Token
     */
    public func getBotToken(): String {
        return this.config.getBotToken()
    }
    
    /**
     * 启用/禁用 Mock 模式
     * Mock 模式使用预设数据，真实模式调用 Telegram API
     */
    public func setMockMode(enabled: Bool): ApiClient {
        this.useMock = enabled
        this.httpClient.setMockMode(enabled)
        return this
    }
    
    /**
     * 是否处于 Mock 模式
     */
    public func isMockMode(): Bool {
        return this.useMock
    }
    
    /**
     * 获取 Bot API 实例（用于高级操作）
     */
    public func getBotApi(): TelegramBotApi {
        return this.botApi
    }
    
    /**
     * 验证 Bot Token 是否有效
     */
    public func validateToken(): Bool {
        if (this.useMock) {
            return this.config.hasToken()
        }
        return this.botApi.validateToken()
    }
    
    // ==================== 认证相关 API ====================
    
    /**
     * 发送验证码（Mock 实现）
     * 真实 Telegram 使用 MTProto，这里简化为 Bot API 风格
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
     * 验证验证码（Mock 实现）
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
     * Bot API: sendMessage
     * 
     * Phase 4.2: 支持 Mock/Real 模式切换
     */
    public func sendMessage(chatId: Int64, text: String): ApiResult<MessageResult> {
        // 真实模式：使用 TelegramBotApi
        if (!this.useMock) {
            let apiResult = this.botApi.sendMessage(chatId, text)
            return this.convertBotApiResult(apiResult)
        }
        
        // Mock 模式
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
     * 获取更新（新消息）
     * Bot API: getUpdates
     * 
     * Phase 4.2: 支持 Mock/Real 模式切换
     */
    public func getUpdates(offset: Int64, limit!: Int64 = 100, timeout!: Int64 = 0): ApiResult<ArrayList<UpdateResult>> {
        // 真实模式：使用 TelegramBotApi
        if (!this.useMock) {
            let apiResult = this.botApi.getUpdates(offset: offset, limit: limit, timeout: timeout)
            return this.convertUpdatesResult(apiResult)
        }
        
        // Mock 模式
        var url = "/getUpdates?offset=${offset}&limit=${limit}"
        if (timeout > 0) {
            url += "&timeout=${timeout}"
        }
        
        let response = this.httpClient.get(url)
        return this.parseArrayResponse(response, { json: JsonObject =>
            let result = UpdateResult()
            result.updateId = json.getInt("update_id")
            
            // 解析消息
            if (json.has("message")) {
                let msgJson = json.getObject("message")
                result.message = Some(this.parseMessageFromJson(msgJson))
            }
            
            return result
        })
    }
    
    /**
     * 获取 Bot 信息（真实 API）
     */
    public func getMe(): ApiResult<TgUser> {
        if (this.useMock) {
            // Mock 模式返回假数据
            let result = ApiResult<TgUser>()
            let user = TgUser()
            user.id = 123456789
            user.isBot = true
            user.firstName = "Test Bot"
            user.username = "test_bot"
            result.ok = true
            result.result = Some(user)
            return result
        }
        
        // 真实模式
        let apiResult = this.botApi.getMe()
        let result = ApiResult<TgUser>()
        result.ok = apiResult.ok
        result.errorCode = apiResult.errorCode
        result.description = apiResult.description
        if (apiResult.hasResult()) {
            result.result = Some(apiResult.getResult())
        }
        return result
    }
    
    // ==================== 聊天列表相关 API ====================
    
    /**
     * 获取聊天列表（Mock 实现）
     * 注意：真实 Bot API 没有直接获取聊天列表的方法
     *       这里为 MVP 演示实现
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
    
    /**
     * 获取聊天历史消息（Mock 实现）
     */
    public func getMessages(chatId: Int64, limit!: Int64 = 50): ApiResult<ArrayList<MessageResult>> {
        let response = this.httpClient.get("/messages?chat_id=${chatId}&limit=${limit}")
        return this.parseArrayResponse(response, { json: JsonObject =>
            let result = MessageResult()
            result.messageId = json.getInt("id")
            result.text = json.getString("text")
            result.isSent = json.getBool("is_sent")
            result.time = json.getString("time")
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
    
    /**
     * 从 JSON 解析消息对象
     */
    private func parseMessageFromJson(json: JsonObject): MessageResult {
        let msg = MessageResult()
        msg.messageId = json.getInt("message_id")
        msg.date = json.getInt("date")
        msg.text = json.getString("text")
        
        if (json.has("from")) {
            let fromJson = json.getObject("from")
            msg.fromId = fromJson.getInt("id")
            msg.fromName = fromJson.getString("first_name")
        }
        
        if (json.has("chat")) {
            let chatJson = json.getObject("chat")
            msg.chatId = chatJson.getInt("id")
        }
        
        return msg
    }
    
    // ==================== Bot API 结果转换 ====================
    
    /**
     * 将 BotApiResponse<TgMessage> 转换为 ApiResult<MessageResult>
     */
    private func convertBotApiResult(apiResult: BotApiResponse<TgMessage>): ApiResult<MessageResult> {
        let result = ApiResult<MessageResult>()
        result.ok = apiResult.ok
        result.errorCode = apiResult.errorCode
        result.description = apiResult.description
        
        if (apiResult.hasResult()) {
            let tgMsg = apiResult.getResult()
            let msg = MessageResult()
            msg.messageId = tgMsg.messageId
            msg.date = tgMsg.date
            msg.text = tgMsg.text
            
            if (tgMsg.from.isSome()) {
                let from = tgMsg.from.getOrThrow()
                msg.fromId = from.id
                msg.fromName = from.getDisplayName()
            }
            
            if (tgMsg.chat.isSome()) {
                msg.chatId = tgMsg.chat.getOrThrow().id
            }
            
            result.result = Some(msg)
        }
        
        return result
    }
    
    /**
     * 将 BotApiResponse<ArrayList<TgUpdate>> 转换为 ApiResult<ArrayList<UpdateResult>>
     */
    private func convertUpdatesResult(apiResult: BotApiResponse<ArrayList<TgUpdate>>): ApiResult<ArrayList<UpdateResult>> {
        let result = ApiResult<ArrayList<UpdateResult>>()
        result.ok = apiResult.ok
        result.errorCode = apiResult.errorCode
        result.description = apiResult.description
        
        if (apiResult.hasResult()) {
            let tgUpdates = apiResult.getResult()
            var updates = ArrayList<UpdateResult>()
            
            for (tgUpdate in tgUpdates) {
                let update = UpdateResult()
                update.updateId = tgUpdate.updateId
                
                if (tgUpdate.hasMessage()) {
                    let tgMsg = tgUpdate.message.getOrThrow()
                    let msg = MessageResult()
                    msg.messageId = tgMsg.messageId
                    msg.date = tgMsg.date
                    msg.text = tgMsg.text
                    
                    if (tgMsg.from.isSome()) {
                        let from = tgMsg.from.getOrThrow()
                        msg.fromId = from.id
                        msg.fromName = from.getDisplayName()
                    }
                    
                    if (tgMsg.chat.isSome()) {
                        msg.chatId = tgMsg.chat.getOrThrow().id
                    }
                    
                    update.message = Some(msg)
                }
                
                updates.add(update)
            }
            
            result.result = Some(updates)
        }
        
        return result
    }
}

// ==================== API 响应模型 ====================

/**
 * 通用 API 响应包装
 */
public class ApiResult<T> {
    // 请求是否成功
    public var ok: Bool = false
    
    // 结果数据
    public var result: Option<T> = None<T>
    
    // 错误码
    public var errorCode: Int32 = 0
    
    // 错误描述
    public var description: String = ""
    
    /**
     * 检查是否有结果
     */
    public func hasResult(): Bool {
        return this.ok && this.result.isSome()
    }
    
    /**
     * 获取结果（如果有）
     */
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

/**
 * 更新结果（用于轮询新消息）
 */
public class UpdateResult {
    public var updateId: Int64 = 0
    public var message: Option<MessageResult> = None<MessageResult>
}
