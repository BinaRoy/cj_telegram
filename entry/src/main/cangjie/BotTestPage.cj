package ohos_app_cangjie_entry

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import std.collection.ArrayList
import std.sync.*
import std.time.*
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.models.Message
import ohos_app_cangjie_entry.components.MessageBubble
import kit.ArkUI.launch
/**
 * Bot 实时聊天页面
 * 
 * 功能：
 * - 连接 Telegram Bot
 * - 自动轮询获取新消息（Timer.repeat 每 3 秒）
 * - 发送 Bot 回复
 * - 聊天气泡 UI（收到消息=左侧灰色，发送消息=右侧蓝色）
 * 
 * 使用流程：
 * 1. 点击 "连接 Bot" 验证 Token 并启动自动轮询
 * 2. 在 Telegram 上给 Bot 发消息，消息会自动显示在左侧
 * 3. 在输入框输入回复，点击发送，消息显示在右侧
 * 4. Bot 的回复会出现在 Telegram 对话中
 */
@Component
public class BotTestPage {
    // 导航栈
    public var pageStack: NavPathStack = NavPathStack()
    
    // Bot 连接状态
    @State var isConnected: Bool = false
    @State var botInfo: String = ""
    
    // 聊天消息列表（统一显示收发消息）
    @State var chatMessages: ArrayList<Message> = ArrayList<Message>()
    
    // 当前聊天对象
    @State var currentChatId: Int64 = 0
    @State var currentChatName: String = ""
    
    // 输入框内容
    @State var inputText: String = ""
    
    // 状态提示
    @State var statusText: String = "点击「连接 Bot」开始"
    @State var isLoading: Bool = false
    
    // 内部状态（非 @State，不触发 UI 更新）
    var lastUpdateId: Int64 = 0
    var messageIdCounter: Int64 = 0
    var pollingTimer: Option<Timer> = None<Timer>
    
    /**
     * 页面销毁时停止轮询，释放资源
     */
    public func aboutToDisappear() {
        this.stopPolling()
    }
    
    // ==================== 连接管理 ====================
    
    /**
     * 连接 Bot
     * 使用 spawn 在后台线程执行网络请求，避免阻塞 UI
     * 使用 launch 切回 UI 线程更新 @State
     */
    private func connectBot() {
        this.isLoading = true
        this.statusText = "正在连接..."
        
        spawn {
            let api = TelegramBotApi.getInstance()
            let result = api.getMe()
            
            // 切换到 UI 线程更新状态
            launch {
                if (result.ok) {
                    let bot = result.getResult()
                    this.isConnected = true
                    this.botInfo = "Bot: ${bot.firstName}"
                    if (bot.username.size > 0) {
                        this.botInfo += " (@${bot.username})"
                    }
                    this.statusText = "已连接，消息自动刷新中..."
                    // 启动自动轮询
                    this.startPolling()
                } else {
                    this.statusText = "连接失败: ${result.description}"
                }
                this.isLoading = false
            }
        }
    }
    
    /**
     * 断开连接，清空所有状态
     */
    private func disconnect() {
        this.stopPolling()
        this.isConnected = false
        this.botInfo = ""
        this.currentChatId = 0
        this.currentChatName = ""
        this.chatMessages = ArrayList<Message>()
        this.lastUpdateId = 0
        this.statusText = "已断开连接"
    }
    
    // ==================== 自动轮询 ====================
    
    /**
     * 启动自动轮询
     * 使用 Timer.repeat 每 3 秒调用 getUpdates
     * Timer 回调在后台线程运行，内部使用 launch 更新 UI 状态
     * style: Skip 确保上一次轮询未完成时不会启动新一轮
     */
    private func startPolling() {
        if (this.pollingTimer.isSome()) {
            return
        }
        
        this.pollingTimer = Some(Timer.repeat(
            Duration.second * 1,
            Duration.second * 3,
            { => this.pollOnce() },
            style: CatchupStyle.Skip
        ))
    }
    
    /**
     * 停止自动轮询
     */
    private func stopPolling() {
        if (this.pollingTimer.isSome()) {
            this.pollingTimer.getOrThrow().cancel()
            this.pollingTimer = None<Timer>
        }
    }
    
    /**
     * 单次轮询（在后台线程执行）
     * 调用 getUpdates 获取新消息，通过 launch 更新 UI 聊天列表
     */
    private func pollOnce() {
        let api = TelegramBotApi.getInstance()
        var offset: Int64 = 0
        if (this.lastUpdateId > 0) {
            offset = this.lastUpdateId + 1
        }
        
        let result = api.getUpdates(offset: offset, timeout: 0)
        
        if (!result.ok) {
            return
        }
        
        let updates = result.getResult()
        if (updates.size == 0) {
            return
        }
        
        // 在后台线程预处理数据
        // 使用 let 声明，避免 lambda 捕获 var 导致编译错误
        let newMessages = ArrayList<Message>()
        var maxUpdateId = this.lastUpdateId
        var latestChatId: Int64 = 0
        var latestChatName: String = ""
        
        for (update in updates) {
            if (update.hasMessage()) {
                let tgMsg = update.message.getOrThrow()
                this.messageIdCounter += 1
                
                let chatMsg = Message()
                chatMsg.id = this.messageIdCounter
                chatMsg.content = tgMsg.text
                chatMsg.time = this.formatTimestamp(tgMsg.date)
                chatMsg.isSent = false
                chatMsg.status = "received"
                chatMsg.senderId = this.extractSenderId(tgMsg)
                chatMsg.senderName = tgMsg.getSenderName()
                newMessages.add(chatMsg)
                
                latestChatId = tgMsg.getChatId()
                latestChatName = tgMsg.getSenderName()
            }
            
            if (update.updateId > maxUpdateId) {
                maxUpdateId = update.updateId
            }
        }
        
        this.lastUpdateId = maxUpdateId
        
        // 切换到 UI 线程更新聊天列表
        if (newMessages.size > 0) {
            // 将 var 值复制到 let，避免 launch lambda 捕获可变变量
            let finalChatId = latestChatId
            let finalChatName = latestChatName
            
            launch {
                if (finalChatId != 0) {
                    this.currentChatId = finalChatId
                    this.currentChatName = finalChatName
                }
                
                // 创建新列表以触发 @State 更新
                let updatedList = ArrayList<Message>()
                for (existing in this.chatMessages) {
                    updatedList.add(existing)
                }
                for (newMsg in newMessages) {
                    updatedList.add(newMsg)
                }
                this.chatMessages = updatedList
            }
        }
    }
    
    // ==================== 发送消息 ====================
    
    /**
     * 发送消息
     * 使用乐观更新：先将消息显示在聊天列表，然后在后台发送到 API
     */
    private func sendMessage() {
        if (!this.isConnected || this.currentChatId == 0 || this.inputText.size == 0) {
            return
        }
        
        let textToSend = this.inputText
        this.inputText = ""
        
        // 乐观更新：立即添加到聊天列表
        this.messageIdCounter += 1
        let localMsg = Message()
        localMsg.id = this.messageIdCounter
        localMsg.content = textToSend
        localMsg.isSent = true
        localMsg.status = "sending"
        localMsg.senderName = "Bot"
        this.addMessageToList(localMsg)
        
        // 在后台线程发送消息
        let chatId = this.currentChatId
        spawn {
            let api = TelegramBotApi.getInstance()
            let result = api.sendMessage(chatId, textToSend)
            
            if (!result.ok) {
                launch {
                    this.statusText = "发送失败: ${result.description}"
                }
            }
        }
    }
    
    // ==================== 辅助方法 ====================
    
    /**
     * 添加消息到聊天列表
     * 创建新列表并重新赋值以触发 @State 更新
     */
    private func addMessageToList(msg: Message) {
        var newList = ArrayList<Message>()
        for (existing in this.chatMessages) {
            newList.add(existing)
        }
        newList.add(msg)
        this.chatMessages = newList
    }
    
    /**
     * 提取发送者 ID（安全解包 Option<TgUser>）
     */
    private func extractSenderId(msg: TgMessage): Int64 {
        if (msg.from.isSome()) {
            return msg.from.getOrThrow().id
        }
        return 0
    }
    
    /**
     * 格式化 Unix 时间戳为时间字符串 (HH:mm)
     * 注意：当前使用 UTC 时间，后续可根据需要改为本地时间
     */
    private func formatTimestamp(timestamp: Int64): String {
        if (timestamp == 0) {
            return ""
        }
        let totalMinutes = (timestamp / 60) % (24 * 60)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        var hourStr = "${hours}"
        if (hours < 10) {
            hourStr = "0${hours}"
        }
        var minStr = "${minutes}"
        if (minutes < 10) {
            minStr = "0${minutes}"
        }
        return "${hourStr}:${minStr}"
    }
    
    // ==================== UI 辅助方法 ====================
    // （仓颉 ArkUI 不支持三元运算符，使用辅助方法替代）
    
    private func getDisplayBotInfo(): String {
        if (this.botInfo.size > 0) {
            return this.botInfo
        }
        return "未连接"
    }
    
    private func getStatusColor(): UInt32 {
        if (this.isConnected) {
            return 0x28A745
        }
        return 0x999999
    }
    
    private func getSendButtonColor(): UInt32 {
        if (this.currentChatId != 0 && this.inputText.size > 0) {
            return 0x317AFF
        }
        return 0xCCCCCC
    }
    
    // ==================== UI 构建 ====================
    
    public func build() {
        NavDestination() {
            Column {
                // 顶部状态栏：Bot 信息 + 连接/断开按钮
                Row {
                    Text(this.getDisplayBotInfo())
                        .fontSize(16)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.getStatusColor())
                    
                    Blank()
                    
                    if (this.isConnected) {
                        // 已连接：显示自动刷新状态 + 断开按钮
                        Text("自动刷新中")
                            .fontSize(12)
                            .fontColor(0x28A745)
                            .margin(right: 8)
                        
                        Button("断开")
                            .height(32)
                            .fontSize(12)
                            .borderRadius(16)
                            .backgroundColor(0xDC3545)
                            .fontColor(0xFFFFFF)
                            .onClick({ evt =>
                                this.disconnect()
                            })
                    } else {
                        // 未连接：显示连接按钮
                        Button("连接 Bot")
                            .height(32)
                            .fontSize(12)
                            .borderRadius(16)
                            .backgroundColor(0x317AFF)
                            .fontColor(0xFFFFFF)
                            .enabled(!this.isLoading)
                            .onClick({ evt =>
                                this.connectBot()
                            })
                    }
                }
                .width(100.percent)
                .padding(12)
                .backgroundColor(0xF8F8F8)
                
                // 状态提示栏（未连接或加载中时显示）
                if (!this.isConnected || this.isLoading) {
                    Text(this.statusText)
                        .fontSize(13)
                        .fontColor(0x666666)
                        .padding(8)
                        .width(100.percent)
                        .backgroundColor(0xFFFBE6)
                }
                
                // 聊天消息区域（聊天气泡）
                // 收到的消息：左侧灰色气泡
                // 发送的消息：右侧蓝色气泡
                List(space: 4) {
                    ForEach(this.chatMessages.toArray(), { message: Message, index: Int64 =>
                        ListItem {
                            MessageBubble(message: message)
                        }
                    })
                }
                .width(100.percent)
                .layoutWeight(1)
                .backgroundColor(0xF7F7F7)
                .scrollBar(BarState.Auto)
                
                // 底部输入栏
                Row {
                    TextInput(text: this.inputText, placeholder: "输入消息...")
                        .onChange({ value: String =>
                            this.inputText = value
                        })
                        .layoutWeight(1)
                        .height(44)
                        .backgroundColor(0xF5F5F5)
                        .borderRadius(22)
                        .padding(left: 16, right: 16)
                    
                    Button("发送")
                        .width(64)
                        .height(44)
                        .fontSize(14)
                        .fontColor(0xFFFFFF)
                        .backgroundColor(this.getSendButtonColor())
                        .borderRadius(22)
                        .margin(left: 8)
                        .enabled(this.isConnected && this.currentChatId != 0 && this.inputText.size > 0)
                        .onClick({ evt =>
                            this.sendMessage()
                        })
                }
                .width(100.percent)
                .padding(left: 12, right: 12, top: 8, bottom: 8)
                .backgroundColor(0xFFFFFF)
                .borderWidth(1)
                .borderColor(0xE0E0E0)
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)
        }
        .title("Bot 实时聊天")
    }
}
