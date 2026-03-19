package ohos_app_cangjie_entry.services

import std.collection.*

/**
 * Telegram 消息轮询服务
 * 对应 iOS TelegramCore/Sources/State/AccountStateManager.swift
 * 
 * 使用 Long Polling 持续获取新消息
 * 
 * 工作原理：
 * 1. 调用 getUpdates API，设置 timeout 参数
 * 2. Telegram 服务器会保持连接，直到有新消息或超时
 * 3. 收到响应后，更新 offset 并重新请求
 * 
 * 使用方式：
 * ```cangjie
 * let poller = UpdatePoller.getInstance()
 * 
 * // 设置消息回调
 * poller.setOnMessageReceived({ msg =>
 *     println("New message: ${msg.text}")
 * })
 * 
 * // 开始轮询
 * poller.start()
 * 
 * // 停止轮询
 * poller.stop()
 * ```
 */
public class UpdatePoller {
    // Telegram Bot API 实例
    private var api: TelegramBotApi
    
    // 配置
    private var config: BotApiConfig
    
    // 是否正在轮询
    private var isPolling: Bool = false
    
    // 是否应该停止
    private var shouldStop: Bool = false
    
    // 上一次更新的 ID（用于 offset）
    private var lastUpdateId: Int64 = 0
    
    // 消息接收回调
    private var onMessageReceived: Option<(TgMessage) -> Unit> = None<(TgMessage) -> Unit>
    
    // 更新接收回调（包含所有类型的更新）
    private var onUpdateReceived: Option<(TgUpdate) -> Unit> = None<(TgUpdate) -> Unit>
    
    // 错误回调
    private var onError: Option<(String) -> Unit> = None<(String) -> Unit>
    
    // 连接状态回调
    private var onConnectionStateChanged: Option<(Bool) -> Unit> = None<(Bool) -> Unit>
    
    // 单例实例
    private static var _instance: Option<UpdatePoller> = None<UpdatePoller>
    
    /**
     * 构造函数
     */
    public init() {
        this.api = TelegramBotApi.getInstance()
        this.config = BotApiConfig.getInstance()
    }
    
    /**
     * 使用指定 API 实例构造
     */
    public init(api: TelegramBotApi) {
        this.api = api
        this.config = api.getConfig()
    }
    
    /**
     * 获取单例实例
     */
    public static func getInstance(): UpdatePoller {
        if (UpdatePoller._instance.isNone()) {
            UpdatePoller._instance = Some(UpdatePoller())
        }
        return UpdatePoller._instance.getOrThrow()
    }
    
    // ==================== 回调设置 ====================
    
    /**
     * 设置消息接收回调
     * 当收到新消息时调用
     */
    public func setOnMessageReceived(callback: (TgMessage) -> Unit): UpdatePoller {
        this.onMessageReceived = Some(callback)
        return this
    }
    
    /**
     * 设置更新接收回调
     * 当收到任何类型的更新时调用
     */
    public func setOnUpdateReceived(callback: (TgUpdate) -> Unit): UpdatePoller {
        this.onUpdateReceived = Some(callback)
        return this
    }
    
    /**
     * 设置错误回调
     */
    public func setOnError(callback: (String) -> Unit): UpdatePoller {
        this.onError = Some(callback)
        return this
    }
    
    /**
     * 设置连接状态回调
     */
    public func setOnConnectionStateChanged(callback: (Bool) -> Unit): UpdatePoller {
        this.onConnectionStateChanged = Some(callback)
        return this
    }
    
    // ==================== 轮询控制 ====================
    
    /**
     * 开始轮询
     */
    public func start() {
        if (this.isPolling) {
            return
        }
        
        if (!this.config.hasToken()) {
            this.notifyError("Bot Token not configured")
            return
        }
        
        this.isPolling = true
        this.shouldStop = false
        this.notifyConnectionState(true)
        
        // 开始轮询循环
        this.pollLoop()
    }
    
    /**
     * 停止轮询
     */
    public func stop() {
        this.shouldStop = true
        this.isPolling = false
        this.notifyConnectionState(false)
    }
    
    /**
     * 是否正在轮询
     */
    public func isActive(): Bool {
        return this.isPolling && !this.shouldStop
    }
    
    /**
     * 获取上一次更新 ID
     */
    public func getLastUpdateId(): Int64 {
        return this.lastUpdateId
    }
    
    /**
     * 重置更新 ID（从头开始接收）
     */
    public func resetOffset() {
        this.lastUpdateId = 0
    }
    
    // ==================== 内部方法 ====================
    
    /**
     * 轮询循环
     * 注意：由于仓颉可能不支持真正的异步，这里使用同步方式
     * 实际使用时可能需要在单独的线程中运行
     */
    private func pollLoop() {
        while (!this.shouldStop) {
            this.pollOnce()
        }
        
        this.isPolling = false
    }
    
    /**
     * 单次轮询
     */
    public func pollOnce() {
        // 计算 offset
        let offset = this.lastUpdateId + 1
        
        // 调用 getUpdates
        let result = this.api.getUpdates(
            offset: offset,
            limit: this.config.getPollingLimit(),
            timeout: this.config.getPollingTimeout()
        )
        
        if (!result.ok) {
            this.notifyError("getUpdates failed: ${result.description}")
            return
        }
        
        let updates = result.getResult()
        
        // 处理每个更新
        for (update in updates) {
            this.processUpdate(update)
            
            // 更新 offset
            if (update.updateId > this.lastUpdateId) {
                this.lastUpdateId = update.updateId
            }
        }
    }
    
    /**
     * 处理单个更新
     */
    private func processUpdate(update: TgUpdate) {
        // 通知更新回调
        if (this.onUpdateReceived.isSome()) {
            this.onUpdateReceived.getOrThrow()(update)
        }
        
        // 通知消息回调
        if (update.hasMessage() && this.onMessageReceived.isSome()) {
            let msg = update.message.getOrThrow()
            this.onMessageReceived.getOrThrow()(msg)
        }
    }
    
    /**
     * 通知错误
     */
    private func notifyError(error: String) {
        if (this.onError.isSome()) {
            this.onError.getOrThrow()(error)
        }
    }
    
    /**
     * 通知连接状态变化
     */
    private func notifyConnectionState(connected: Bool) {
        if (this.onConnectionStateChanged.isSome()) {
            this.onConnectionStateChanged.getOrThrow()(connected)
        }
    }
}

// ==================== 轮询状态 ====================

/**
 * 轮询状态枚举
 */
public enum PollingState {
    | IDLE        // 空闲
    | CONNECTING  // 连接中
    | POLLING     // 轮询中
    | ERROR       // 错误
    | STOPPED     // 已停止
}

/**
 * 轮询统计信息
 */
public class PollingStats {
    // 总请求次数
    public var totalRequests: Int64 = 0
    
    // 成功次数
    public var successCount: Int64 = 0
    
    // 失败次数
    public var errorCount: Int64 = 0
    
    // 收到的更新总数
    public var totalUpdates: Int64 = 0
    
    // 收到的消息总数
    public var totalMessages: Int64 = 0
    
    // 最后一次请求时间
    public var lastRequestTime: Int64 = 0
    
    // 最后一次成功时间
    public var lastSuccessTime: Int64 = 0
}
