package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.models.CallRecord
import std.collection.ArrayList

// CallService, TelegramVoipService, RealMessageService 通过同包可见性访问

/**
 * 通话记录列表服务 (CallListUI)
 *
 * 封装通话记录列表相关 TL 方法，聚焦列表展示逻辑。
 * 委托 CallService 处理 messages.search、messages.deleteMessages，
 * 委托 TelegramVoipService 处理 phone.getCallConfig，
 * 委托 RealMessageService 处理 messages.readHistory（标记已读）。
 *
 * 对应 iOS: CallListController, EngineCallList
 * TL 方法: messages.search, phone.getCallConfig, messages.readHistory
 */
private var _callListServiceInstance: Option<CallListService> = None

public func getCallListService(): CallListService {
    match (_callListServiceInstance) {
        case Some(s) => s
        case None =>
            let s = CallListService()
            _callListServiceInstance = Some(s)
            s
    }
}

public class CallListService {
    private let callService = getCallService()
    private let voipService = getTelegramVoipService()
    private let messageService = getRealMessageService()

    /**
     * 获取通话记录列表
     * 委托 CallService.loadRealCallHistory (messages.search + inputMessagesFilterPhoneCalls)
     */
    public func getCallList(filterMissedOnly: Bool): Unit {
        this.callService.loadRealCallHistory(filterMissedOnly)
    }

    /**
     * 获取当前缓存的通话记录
     */
    public func getCallList(): ArrayList<CallRecord> {
        return this.callService.getCallHistory()
    }

    /**
     * 加载更多通话记录（分页）
     */
    public func loadMoreCallList(offsetMsgId: Int32, offsetDate: Int32): Unit {
        this.callService.loadMoreCallHistory(offsetMsgId, offsetDate)
    }

    /**
     * 注册通话记录变化回调
     */
    public func setCallListChangedCallback(cb: (ArrayList<CallRecord>) -> Unit): Unit {
        this.callService.setCallHistoryChangedCallback(cb)
    }

    /**
     * 清除通话记录变化回调
     */
    public func clearCallListChangedCallback(): Unit {
        this.callService.clearCallHistoryChangedCallback()
    }

    /**
     * 删除通话记录
     * 委托 CallService.deleteCallRecords (messages.deleteMessages)
     */
    public func deleteCallRecords(msgIds: ArrayList<Int32>): Bool {
        return this.callService.deleteCallRecords(msgIds)
    }

    /**
     * 获取通话配置
     * 委托 TelegramVoipService.getCallConfig (phone.getCallConfig)
     */
    public func getCallConfig(): Option<String> {
        return this.voipService.getCallConfig()
    }

    /**
     * 标记通话消息已读
     * 委托 RealMessageService.markAsRead (messages.readHistory)
     * peerId: 对方用户 ID（1:1 通话）
     * maxMsgId: 已读到的最大消息 ID
     */
    public func markCallAsRead(peerId: Int64, maxMsgId: Int32): Unit {
        if (peerId <= 0) { return }
        this.messageService.markAsRead("user", peerId, maxMsgId)
        Hilog.info(0, "CjTelegram", "[CallListService] markCallAsRead done")
    }
}
