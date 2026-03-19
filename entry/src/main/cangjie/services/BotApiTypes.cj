package ohos_app_cangjie_entry.services

import std.collection.*

/**
 * Telegram Bot API 标准数据类型
 * 对应 iOS TelegramApi/Sources/Api*.swift
 * 
 * 参考文档：https://core.telegram.org/bots/api#available-types
 * 
 * 这些类型与 Telegram Bot API 返回的 JSON 结构一一对应
 */

// ==================== 用户类型 ====================

/**
 * Telegram 用户
 * https://core.telegram.org/bots/api#user
 */
public class TgUser {
    // 用户唯一标识符
    public var id: Int64 = 0
    
    // 是否是 Bot
    public var isBot: Bool = false
    
    // 用户名字
    public var firstName: String = ""
    
    // 用户姓氏（可选）
    public var lastName: String = ""
    
    // 用户名（@username，可选）
    public var username: String = ""
    
    // 用户语言代码（可选，如 "en", "zh"）
    public var languageCode: String = ""
    
    // 是否是 Premium 用户（可选）
    public var isPremium: Bool = false
    
    /**
     * 获取显示名称
     */
    public func getDisplayName(): String {
        if (this.lastName.size > 0) {
            return this.firstName + " " + this.lastName
        }
        return this.firstName
    }
    
    /**
     * 从 JSON 解析
     */
    public static func fromJson(json: JsonObject): TgUser {
        let user = TgUser()
        user.id = json.getInt("id")
        user.isBot = json.getBool("is_bot")
        user.firstName = json.getString("first_name")
        user.lastName = json.getString("last_name")
        user.username = json.getString("username")
        user.languageCode = json.getString("language_code")
        user.isPremium = json.getBool("is_premium")
        return user
    }
}

// ==================== 聊天类型 ====================

/**
 * 聊天类型枚举
 */
public enum TgChatType {
    | PRIVATE      // 私聊
    | GROUP        // 普通群组
    | SUPERGROUP   // 超级群组
    | CHANNEL      // 频道
    | UNKNOWN      // 未知
}

/**
 * Telegram 聊天
 * https://core.telegram.org/bots/api#chat
 */
public class TgChat {
    // 聊天唯一标识符
    public var id: Int64 = 0
    
    // 聊天类型（"private", "group", "supergroup", "channel"）
    public var type_: String = ""
    
    // 聊天标题（群组/频道）
    public var title: String = ""
    
    // 用户名字（私聊）
    public var firstName: String = ""
    
    // 用户姓氏（私聊）
    public var lastName: String = ""
    
    // 用户名（@username）
    public var username: String = ""
    
    // 聊天描述（可选）
    public var description: String = ""
    
    /**
     * 获取聊天类型枚举
     */
    public func getChatType(): TgChatType {
        match (this.type_) {
            case "private" => TgChatType.PRIVATE
            case "group" => TgChatType.GROUP
            case "supergroup" => TgChatType.SUPERGROUP
            case "channel" => TgChatType.CHANNEL
            case _ => TgChatType.UNKNOWN
        }
    }
    
    /**
     * 获取显示名称
     */
    public func getDisplayName(): String {
        // 群组/频道使用 title
        if (this.title.size > 0) {
            return this.title
        }
        // 私聊使用用户名
        if (this.lastName.size > 0) {
            return this.firstName + " " + this.lastName
        }
        if (this.firstName.size > 0) {
            return this.firstName
        }
        // 使用 @username
        if (this.username.size > 0) {
            return "@" + this.username
        }
        return "Chat ${this.id}"
    }
    
    /**
     * 是否是私聊
     */
    public func isPrivate(): Bool {
        return this.type_ == "private"
    }
    
    /**
     * 是否是群组
     */
    public func isGroup(): Bool {
        return this.type_ == "group" || this.type_ == "supergroup"
    }
    
    /**
     * 从 JSON 解析
     */
    public static func fromJson(json: JsonObject): TgChat {
        let chat = TgChat()
        chat.id = json.getInt("id")
        chat.type_ = json.getString("type")
        chat.title = json.getString("title")
        chat.firstName = json.getString("first_name")
        chat.lastName = json.getString("last_name")
        chat.username = json.getString("username")
        chat.description = json.getString("description")
        return chat
    }
}

// ==================== 消息类型 ====================

/**
 * Telegram 消息
 * https://core.telegram.org/bots/api#message
 */
public class TgMessage {
    // 消息唯一标识符
    public var messageId: Int64 = 0
    
    // 消息发送者（可选，频道消息可能没有）
    public var from: Option<TgUser> = None<TgUser>
    
    // 消息所属聊天
    public var chat: Option<TgChat> = None<TgChat>
    
    // 消息发送时间（Unix 时间戳）
    public var date: Int64 = 0
    
    // 文本内容（可选）
    public var text: String = ""
    
    // 回复的消息（可选）
    public var replyToMessage: Option<TgMessage> = None<TgMessage>
    
    // 转发来源的聊天（可选）
    public var forwardFromChat: Option<TgChat> = None<TgChat>
    
    // 转发来源的消息 ID（可选）
    public var forwardFromMessageId: Int64 = 0
    
    /**
     * 获取发送者名称
     */
    public func getSenderName(): String {
        if (this.from.isSome()) {
            return this.from.getOrThrow().getDisplayName()
        }
        return "Unknown"
    }
    
    /**
     * 获取聊天 ID
     */
    public func getChatId(): Int64 {
        if (this.chat.isSome()) {
            return this.chat.getOrThrow().id
        }
        return 0
    }
    
    /**
     * 是否有文本内容
     */
    public func hasText(): Bool {
        return this.text.size > 0
    }
    
    /**
     * 是否是转发消息
     */
    public func isForwarded(): Bool {
        return this.forwardFromChat.isSome() || this.forwardFromMessageId > 0
    }
    
    /**
     * 从 JSON 解析
     */
    public static func fromJson(json: JsonObject): TgMessage {
        let msg = TgMessage()
        msg.messageId = json.getInt("message_id")
        msg.date = json.getInt("date")
        msg.text = json.getString("text")
        msg.forwardFromMessageId = json.getInt("forward_from_message_id")
        
        // 解析发送者
        if (json.has("from")) {
            let fromJson = json.getObject("from")
            msg.from = Some(TgUser.fromJson(fromJson))
        }
        
        // 解析聊天
        if (json.has("chat")) {
            let chatJson = json.getObject("chat")
            msg.chat = Some(TgChat.fromJson(chatJson))
        }
        
        // 解析转发来源
        if (json.has("forward_from_chat")) {
            let fwdJson = json.getObject("forward_from_chat")
            msg.forwardFromChat = Some(TgChat.fromJson(fwdJson))
        }
        
        return msg
    }
}

// ==================== 更新类型 ====================

/**
 * Telegram 更新（用于 getUpdates 轮询）
 * https://core.telegram.org/bots/api#update
 */
public class TgUpdate {
    // 更新唯一标识符
    // 用于 getUpdates 的 offset 参数，避免重复获取
    public var updateId: Int64 = 0
    
    // 新消息（可选）
    public var message: Option<TgMessage> = None<TgMessage>
    
    // 编辑的消息（可选）
    public var editedMessage: Option<TgMessage> = None<TgMessage>
    
    // 频道消息（可选）
    public var channelPost: Option<TgMessage> = None<TgMessage>
    
    // 编辑的频道消息（可选）
    public var editedChannelPost: Option<TgMessage> = None<TgMessage>
    
    /**
     * 获取消息（优先返回新消息）
     */
    public func getMessage(): Option<TgMessage> {
        if (this.message.isSome()) {
            return this.message
        }
        if (this.editedMessage.isSome()) {
            return this.editedMessage
        }
        if (this.channelPost.isSome()) {
            return this.channelPost
        }
        if (this.editedChannelPost.isSome()) {
            return this.editedChannelPost
        }
        return None<TgMessage>
    }
    
    /**
     * 是否有新消息
     */
    public func hasMessage(): Bool {
        return this.message.isSome()
    }
    
    /**
     * 是否是编辑消息
     */
    public func isEdited(): Bool {
        return this.editedMessage.isSome() || this.editedChannelPost.isSome()
    }
    
    /**
     * 从 JSON 解析
     */
    public static func fromJson(json: JsonObject): TgUpdate {
        let update = TgUpdate()
        update.updateId = json.getInt("update_id")
        
        if (json.has("message")) {
            let msgJson = json.getObject("message")
            update.message = Some(TgMessage.fromJson(msgJson))
        }
        
        if (json.has("edited_message")) {
            let msgJson = json.getObject("edited_message")
            update.editedMessage = Some(TgMessage.fromJson(msgJson))
        }
        
        if (json.has("channel_post")) {
            let msgJson = json.getObject("channel_post")
            update.channelPost = Some(TgMessage.fromJson(msgJson))
        }
        
        if (json.has("edited_channel_post")) {
            let msgJson = json.getObject("edited_channel_post")
            update.editedChannelPost = Some(TgMessage.fromJson(msgJson))
        }
        
        return update
    }
}

// ==================== API 响应包装 ====================

/**
 * Bot API 响应包装
 * 所有 Bot API 返回的 JSON 都有这个结构：
 * { "ok": true/false, "result": ..., "error_code": ..., "description": ... }
 */
public class BotApiResponse<T> {
    // 请求是否成功
    public var ok: Bool = false
    
    // 结果数据
    public var result: Option<T> = None<T>
    
    // 错误码（失败时）
    public var errorCode: Int32 = 0
    
    // 错误描述（失败时）
    public var description: String = ""
    
    /**
     * 创建成功响应
     */
    public static func success<T>(data: T): BotApiResponse<T> {
        let resp = BotApiResponse<T>()
        resp.ok = true
        resp.result = Some(data)
        return resp
    }
    
    /**
     * 创建失败响应
     */
    public static func failure<T>(code: Int32, desc: String): BotApiResponse<T> {
        let resp = BotApiResponse<T>()
        resp.ok = false
        resp.errorCode = code
        resp.description = desc
        return resp
    }
    
    /**
     * 检查是否有结果
     */
    public func hasResult(): Bool {
        return this.ok && this.result.isSome()
    }
    
    /**
     * 获取结果
     */
    public func getResult(): T {
        return this.result.getOrThrow()
    }
}
