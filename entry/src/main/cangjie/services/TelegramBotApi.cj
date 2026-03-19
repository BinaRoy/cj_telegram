package ohos_app_cangjie_entry.services

import std.collection.*

/**
 * Telegram Bot API 方法封装
 * 对应 iOS TelegramApi/Sources/Api*.swift
 * 
 * 封装所有与 Telegram Bot API 交互的方法
 * 文档：https://core.telegram.org/bots/api
 * 
 * 使用方式：
 * ```cangjie
 * let api = TelegramBotApi.getInstance()
 * 
 * // 验证 Bot Token
 * let meResult = api.getMe()
 * if (meResult.ok) {
 *     println("Bot: ${meResult.getResult().firstName}")
 * }
 * 
 * // 发送消息
 * let sendResult = api.sendMessage(chatId: 12345, text: "Hello!")
 * ```
 */
public class TelegramBotApi {
    // 配置
    private var config: BotApiConfig
    
    // HTTP 客户端
    private var httpClient: HttpClient
    
    // 单例实例
    private static var _instance: Option<TelegramBotApi> = None<TelegramBotApi>
    
    /**
     * 构造函数
     */
    public init() {
        this.config = BotApiConfig.getInstance()
        this.httpClient = HttpClient.getInstance()
        // 真实 API 不使用 Mock
        this.httpClient.setMockMode(false)
    }
    
    /**
     * 使用指定配置构造
     */
    public init(config: BotApiConfig) {
        this.config = config
        this.httpClient = HttpClient.getInstance()
        this.httpClient.setMockMode(false)
    }
    
    /**
     * 获取单例实例
     */
    public static func getInstance(): TelegramBotApi {
        if (TelegramBotApi._instance.isNone()) {
            TelegramBotApi._instance = Some(TelegramBotApi())
        }
        return TelegramBotApi._instance.getOrThrow()
    }
    
    /**
     * 设置配置
     */
    public func setConfig(config: BotApiConfig): TelegramBotApi {
        this.config = config
        return this
    }
    
    /**
     * 获取配置
     */
    public func getConfig(): BotApiConfig {
        return this.config
    }
    
    // ==================== 基础方法 ====================
    
    /**
     * getMe - 获取 Bot 信息
     * https://core.telegram.org/bots/api#getme
     * 
     * 用于验证 Bot Token 是否有效
     */
    public func getMe(): BotApiResponse<TgUser> {
        let url = this.config.getMethodUrl("getMe")
        let response = this.httpClient.get(url)
        
        if (!response.success) {
            return BotApiResponse<TgUser>.failure(response.statusCode, response.errorMessage)
        }
        
        let json = JsonParser.parseObject(response.body)
        if (!json.getBool("ok")) {
            return BotApiResponse<TgUser>.failure(
                Int32(json.getInt("error_code")),
                json.getString("description")
            )
        }
        
        let resultJson = json.getObject("result")
        let user = TgUser.fromJson(resultJson)
        return BotApiResponse<TgUser>.success(user)
    }
    
    // ==================== 消息方法 ====================
    
    /**
     * sendMessage - 发送文本消息
     * https://core.telegram.org/bots/api#sendmessage
     * 
     * @param chatId 目标聊天 ID
     * @param text 消息文本
     * @param replyToMessageId 回复的消息 ID（可选）
     * @param disableNotification 是否静默发送（可选）
     */
    public func sendMessage(
        chatId: Int64,
        text: String,
        replyToMessageId!: Int64 = 0,
        disableNotification!: Bool = false
    ): BotApiResponse<TgMessage> {
        let url = this.config.getMethodUrl("sendMessage")
        
        // 构建请求体
        let body = JsonObject()
        body.setInt("chat_id", chatId)
        body.setString("text", text)
        
        if (replyToMessageId > 0) {
            body.setInt("reply_to_message_id", replyToMessageId)
        }
        
        if (disableNotification) {
            body.setBool("disable_notification", true)
        }
        
        let response = this.httpClient.post(url, JsonParser.stringify(body))
        
        if (!response.success) {
            return BotApiResponse<TgMessage>.failure(response.statusCode, response.errorMessage)
        }
        
        let json = JsonParser.parseObject(response.body)
        if (!json.getBool("ok")) {
            return BotApiResponse<TgMessage>.failure(
                Int32(json.getInt("error_code")),
                json.getString("description")
            )
        }
        
        let resultJson = json.getObject("result")
        let message = TgMessage.fromJson(resultJson)
        return BotApiResponse<TgMessage>.success(message)
    }
    
    /**
     * forwardMessage - 转发消息
     * https://core.telegram.org/bots/api#forwardmessage
     */
    public func forwardMessage(
        chatId: Int64,
        fromChatId: Int64,
        messageId: Int64
    ): BotApiResponse<TgMessage> {
        let url = this.config.getMethodUrl("forwardMessage")
        
        let body = JsonObject()
        body.setInt("chat_id", chatId)
        body.setInt("from_chat_id", fromChatId)
        body.setInt("message_id", messageId)
        
        let response = this.httpClient.post(url, JsonParser.stringify(body))
        
        if (!response.success) {
            return BotApiResponse<TgMessage>.failure(response.statusCode, response.errorMessage)
        }
        
        let json = JsonParser.parseObject(response.body)
        if (!json.getBool("ok")) {
            return BotApiResponse<TgMessage>.failure(
                Int32(json.getInt("error_code")),
                json.getString("description")
            )
        }
        
        let resultJson = json.getObject("result")
        let message = TgMessage.fromJson(resultJson)
        return BotApiResponse<TgMessage>.success(message)
    }
    
    // ==================== 更新方法 ====================
    
    /**
     * getUpdates - 获取更新（Long Polling）
     * https://core.telegram.org/bots/api#getupdates
     * 
     * @param offset 偏移量，上次获取的 update_id + 1
     * @param limit 获取数量限制（1-100）
     * @param timeout 长轮询超时时间（秒）
     */
    public func getUpdates(
        offset!: Int64 = 0,
        limit!: Int64 = 100,
        timeout!: Int64 = 0
    ): BotApiResponse<ArrayList<TgUpdate>> {
        var url = this.config.getMethodUrl("getUpdates")
        url += "?offset=${offset}&limit=${limit}"
        
        if (timeout > 0) {
            url += "&timeout=${timeout}"
        }
        
        let response = this.httpClient.get(url)
        
        if (!response.success) {
            return BotApiResponse<ArrayList<TgUpdate>>.failure(response.statusCode, response.errorMessage)
        }
        
        let json = JsonParser.parseObject(response.body)
        if (!json.getBool("ok")) {
            return BotApiResponse<ArrayList<TgUpdate>>.failure(
                Int32(json.getInt("error_code")),
                json.getString("description")
            )
        }
        
        let resultArray = json.getArray("result")
        var updates = ArrayList<TgUpdate>()
        
        for (obj in resultArray.getObjects()) {
            updates.add(TgUpdate.fromJson(obj))
        }
        
        return BotApiResponse<ArrayList<TgUpdate>>.success(updates)
    }
    
    // ==================== 聊天方法 ====================
    
    /**
     * getChat - 获取聊天信息
     * https://core.telegram.org/bots/api#getchat
     * 
     * @param chatId 聊天 ID
     */
    public func getChat(chatId: Int64): BotApiResponse<TgChat> {
        var url = this.config.getMethodUrl("getChat")
        url += "?chat_id=${chatId}"
        
        let response = this.httpClient.get(url)
        
        if (!response.success) {
            return BotApiResponse<TgChat>.failure(response.statusCode, response.errorMessage)
        }
        
        let json = JsonParser.parseObject(response.body)
        if (!json.getBool("ok")) {
            return BotApiResponse<TgChat>.failure(
                Int32(json.getInt("error_code")),
                json.getString("description")
            )
        }
        
        let resultJson = json.getObject("result")
        let chat = TgChat.fromJson(resultJson)
        return BotApiResponse<TgChat>.success(chat)
    }
    
    /**
     * getChatMemberCount - 获取聊天成员数量
     * https://core.telegram.org/bots/api#getchatmembercount
     */
    public func getChatMemberCount(chatId: Int64): BotApiResponse<Int64> {
        var url = this.config.getMethodUrl("getChatMemberCount")
        url += "?chat_id=${chatId}"
        
        let response = this.httpClient.get(url)
        
        if (!response.success) {
            return BotApiResponse<Int64>.failure(response.statusCode, response.errorMessage)
        }
        
        let json = JsonParser.parseObject(response.body)
        if (!json.getBool("ok")) {
            return BotApiResponse<Int64>.failure(
                Int32(json.getInt("error_code")),
                json.getString("description")
            )
        }
        
        let count = json.getInt("result")
        return BotApiResponse<Int64>.success(count)
    }
    
    // ==================== 辅助方法 ====================
    
    /**
     * 检查 Token 是否有效
     */
    public func validateToken(): Bool {
        if (!this.config.hasToken()) {
            return false
        }
        
        let result = this.getMe()
        return result.ok
    }
    
    /**
     * 设置 Bot Token（便捷方法）
     */
    public func setBotToken(token: String): TelegramBotApi {
        this.config.setBotToken(token)
        return this
    }
}
