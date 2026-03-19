package ohos_app_cangjie_entry.services

import std.collection.ArrayList

/**
 * TelegramCallsService — UI-level call management (TelegramCallsUI)
 *
 * 仅补充 CallService / CallsService 没有的 UI 层协调能力。
 * 不重复实现通话发起/接受/结束逻辑（由 CallService 负责）。
 * 不重复实现群组通话 API（由 CallsService 负责）。
 *
 * 职责：
 * - acceptCall / declineCall — 委托 CallService
 * - mute / speaker / video toggle — 委托 CallService
 * - Call feedback/rating — 委托 CallService.rateCallQuality
 * - Call route selection — 委托 CallService (toggleSpeaker 等)
 * - Group call join screen 数据 — 委托 CallsService.getGroupCall / getGroupParticipants
 * - Toast 通知协调（UI 层，无 TL）
 *
 * iOS 对照: PresentationCall (ringing/active/ended/reconnecting), CallController (accept/decline/mute/speaker/video)
 */
private var _telegramCallsServiceInstance: Option<TelegramCallsService> = None

public func getTelegramCallsService(): TelegramCallsService {
    match (_telegramCallsServiceInstance) {
        case Some(s) => s
        case None =>
            let s = TelegramCallsService()
            _telegramCallsServiceInstance = Some(s)
            s
    }
}

public class TelegramCallsService {

    /**
     * 提交通话评价反馈 (UI 层入口)
     * 委托 CallService.rateCallQuality 发送 phone.setCallRating
     */
    public func submitCallFeedback(callId: Int64, accessHash: Int64, rating: Int32, comment: String): Bool {
        let svc = getCallService()
        return svc.rateCallQuality(callId, accessHash, rating, comment)
    }

    /**
     * 获取群组通话信息 — 用于群组语音聊天加入界面
     * 委托 CallsService.getGroupCall
     */
    public func getGroupCallForJoinScreen(callId: Int64, accessHash: Int64): Option<GroupCallInfo> {
        let svc = getCallsService()
        return svc.getGroupCall(callId, accessHash)
    }

    /**
     * 获取群组通话参与者 — 用于加入界面显示
     * 委托 CallsService.getGroupParticipants
     */
    public func getGroupParticipantsForJoinScreen(callId: Int64, accessHash: Int64, offset: String, limit: Int32): ArrayList<GroupCallParticipantInfo> {
        let svc = getCallsService()
        return svc.getGroupParticipants(callId, accessHash, offset, limit)
    }

    /**
     * 设置扬声器模式 (call route selection)
     * 委托 CallService.setSpeakerMode
     */
    public func setCallRouteSpeaker(enabled: Bool): Unit {
        let svc = getCallService()
        match (svc.getCurrentCall()) {
            case Some(call) =>
                if (call.state == "active" && call.isSpeaker != enabled) {
                    svc.setSpeakerMode(enabled)
                }
            case None => ()
        }
    }

    /**
     * 接听来电 — 委托 CallService.acceptCall
     * 状态需为 ringing
     */
    public func acceptCall(): Bool {
        let svc = getCallService()
        match (svc.getCurrentCall()) {
            case Some(call) =>
                if (call.state == "ringing") {
                    svc.acceptCall()
                    return true
                }
                return false
            case None => return false
        }
    }

    /**
     * 拒绝来电 — 委托 CallService.rejectCall
     */
    public func declineCall(): Bool {
        let svc = getCallService()
        match (svc.getCurrentCall()) {
            case Some(call) =>
                if (call.state == "ringing") {
                    svc.rejectCall()
                    return true
                }
                return false
            case None => return false
        }
    }

    /**
     * 切换静音 — 委托 CallService.toggleMute
     */
    public func setMuted(muted: Bool): Unit {
        let svc = getCallService()
        match (svc.getCurrentCall()) {
            case Some(call) =>
                if (call.isMuted != muted) {
                    svc.toggleMute()
                }
            case None => ()
        }
    }

    /**
     * 切换视频开关 — 委托 CallService.toggleLocalVideo
     */
    public func setVideoEnabled(enabled: Bool): Unit {
        let svc = getCallService()
        match (svc.getCurrentCall()) {
            case Some(call) =>
                if (call.isLocalVideoEnabled != enabled) {
                    svc.toggleLocalVideo()
                }
            case None => ()
        }
    }
}
