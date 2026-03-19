package ohos_app_cangjie_entry.services

/**
 * Telegram Bot API 配置管理
 * 对应 iOS TelegramCore/Sources/Network/NetworkConfig.swift
 * 
 * 管理 Bot Token、API URL、超时设置等配置
 * 
 * 使用方式：
 * ```cangjie
 * let config = BotApiConfig.getInstance()
 * config.setBotToken("123456:ABC...")
 * 
 * // 或者使用链式调用
 * BotApiConfig.getInstance()
 *     .setBotToken("123456:ABC...")
 *     .setTimeout(60000)
 *     .setPollingTimeout(30)
 * ```
 */
public class BotApiConfig {
    // Telegram Bot API 基础 URL
    public static let BASE_URL: String = "https://api.telegram.org"
    
    // Bot Token（格式：123456789:ABCdefGHIjklMNO...）
    // MVP 演示 Token（生产环境请使用环境变量或安全存储）
    private var botToken: String = "8309696823:AAHYgAyqaGUIW_ETfFL7MyBCyJmqpdIqc44"
    
    // 请求超时时间（毫秒）
    private var timeout: Int64 = 30000
    
    // Long Polling 超时时间（秒）
    // Telegram 建议设置为 30 秒左右
    private var pollingTimeout: Int64 = 30
    
    // 每次获取更新的最大数量
    private var pollingLimit: Int64 = 100
    
    // 是否启用调试模式
    private var debugMode: Bool = false
    
    // 单例实例
    private static var _instance: Option<BotApiConfig> = None<BotApiConfig>
    
    /**
     * 获取单例实例
     */
    public static func getInstance(): BotApiConfig {
        if (BotApiConfig._instance.isNone()) {
            BotApiConfig._instance = Some(BotApiConfig())
        }
        return BotApiConfig._instance.getOrThrow()
    }
    
    /**
     * 设置 Bot Token
     * Token 格式：123456789:ABCdefGHIjklMNOpqrsTUVwxyz
     */
    public func setBotToken(token: String): BotApiConfig {
        this.botToken = token
        return this
    }
    
    /**
     * 获取 Bot Token
     */
    public func getBotToken(): String {
        return this.botToken
    }
    
    /**
     * 检查是否已配置 Token
     */
    public func hasToken(): Bool {
        return this.botToken.size > 0
    }
    
    /**
     * 验证 Token 格式
     * 正确格式：数字:字母数字字符串
     */
    public func isValidTokenFormat(): Bool {
        if (this.botToken.size == 0) {
            return false
        }
        
        // 检查是否包含冒号
        let colonIdx = this.botToken.indexOf(":")
        if (colonIdx.isNone()) {
            return false
        }
        
        let idx = colonIdx.getOrThrow()
        // 冒号前应该是数字（Bot ID）
        if (idx == 0) {
            return false
        }
        
        // 冒号后应该有内容（Token 字符串）
        if (idx >= this.botToken.size - 1) {
            return false
        }
        
        return true
    }
    
    /**
     * 获取完整的 API URL
     * 例如：https://api.telegram.org/bot123456:ABC.../
     */
    public func getApiUrl(): String {
        return BotApiConfig.BASE_URL + "/bot" + this.botToken
    }
    
    /**
     * 获取方法的完整 URL
     * 例如：https://api.telegram.org/bot123456:ABC.../sendMessage
     */
    public func getMethodUrl(method: String): String {
        return this.getApiUrl() + "/" + method
    }
    
    /**
     * 设置请求超时时间（毫秒）
     */
    public func setTimeout(timeout: Int64): BotApiConfig {
        this.timeout = timeout
        return this
    }
    
    /**
     * 获取请求超时时间
     */
    public func getTimeout(): Int64 {
        return this.timeout
    }
    
    /**
     * 设置 Long Polling 超时时间（秒）
     */
    public func setPollingTimeout(timeout: Int64): BotApiConfig {
        this.pollingTimeout = timeout
        return this
    }
    
    /**
     * 获取 Long Polling 超时时间
     */
    public func getPollingTimeout(): Int64 {
        return this.pollingTimeout
    }
    
    /**
     * 设置每次获取更新的最大数量
     */
    public func setPollingLimit(limit: Int64): BotApiConfig {
        this.pollingLimit = limit
        return this
    }
    
    /**
     * 获取每次获取更新的最大数量
     */
    public func getPollingLimit(): Int64 {
        return this.pollingLimit
    }
    
    /**
     * 设置调试模式
     */
    public func setDebugMode(enabled: Bool): BotApiConfig {
        this.debugMode = enabled
        return this
    }
    
    /**
     * 是否启用调试模式
     */
    public func isDebugMode(): Bool {
        return this.debugMode
    }
    
    /**
     * 重置配置为默认值
     */
    public func reset(): BotApiConfig {
        this.botToken = ""
        this.timeout = 30000
        this.pollingTimeout = 30
        this.pollingLimit = 100
        this.debugMode = false
        return this
    }
    
    /**
     * 获取配置摘要（用于调试，隐藏敏感信息）
     */
    public func getSummary(): String {
        var tokenDisplay = "(not set)"
        if (this.botToken.size > 10) {
            tokenDisplay = this.botToken[0..5] + "..." + this.botToken[(this.botToken.size - 5)..]
        } else if (this.botToken.size > 0) {
            tokenDisplay = "***"
        }
        
        return "BotApiConfig { token: ${tokenDisplay}, timeout: ${this.timeout}ms, pollingTimeout: ${this.pollingTimeout}s, debug: ${this.debugMode} }"
    }
}
