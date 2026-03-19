package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList

/**
 * 分享控制器服务（Share Controller）
 *
 * 封装转发/分享消息到多个对话的 API 调用。
 * 复用 RealMessageService、RealChatListService、RealContactService，不重复实现。
 *
 * TL 方法：messages.forwardMessages、messages.sendMessage（通过 RealMessageService）
 * iOS 参考：ShareController.swift, ShareControllerNode.swift
 */
private var _shareControllerServiceInstance: Option<ShareControllerService> = None

// 待转发参数（打开 ShareControllerPage 前设置）
private var _pendingFromPeerType: String = "user"
private var _pendingFromPeerId: Int64 = 0
private var _pendingMessageIds: ArrayList<Int32> = ArrayList<Int32>()

public func setPendingForward(fromPeerType: String, fromPeerId: Int64, messageIds: ArrayList<Int32>): Unit {
    _pendingFromPeerType = fromPeerType
    _pendingFromPeerId = fromPeerId
    _pendingMessageIds = messageIds
}

public func getPendingForward(): (String, Int64, ArrayList<Int32>) {
    return (_pendingFromPeerType, _pendingFromPeerId, _pendingMessageIds)
}

public func getShareControllerService(): ShareControllerService {
    match (_shareControllerServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = ShareControllerService()
            _shareControllerServiceInstance = Some(inst)
            return inst
    }
}

/**
 * 分享目标（用户或对话）
 */
public class ShareTarget {
    public var peerType: String = "user"
    public var peerId: Int64 = 0
    public var name: String = ""
    public var avatarText: String = ""
    public var avatarColor: Int64 = 0x317AFF
    public var avatarLocalPath: String = ""
}

public class ShareControllerService {

    /**
     * 获取最近对话列表（用于分享选择）
     * 复用 RealChatListService.getDialogs，不创建新服务
     */
    public func getRecentChatsForShare(limit!: Int32 = 30): ArrayList<ShareTarget> {
        let chatSvc = getRealChatListService()
        let dialogs = chatSvc.getDialogs(limit: limit)
        let result = ArrayList<ShareTarget>()
        for (chat in dialogs) {
            let t = ShareTarget()
            t.peerType = chat.peerType
            t.peerId = chat.id
            t.name = chat.name
            t.avatarText = if (chat.avatarText.size > 0) { chat.avatarText } else { "?" }
            t.avatarColor = chat.avatarColor
            t.avatarLocalPath = chat.avatarLocalPath
            result.add(t)
        }
        return result
    }

    /**
     * 获取联系人列表（用于分享选择）
     * 复用 RealContactService.getContacts，不创建新服务
     */
    public func getContactsForShare(): ArrayList<ShareTarget> {
        let contactSvc = getRealContactService()
        let contacts = contactSvc.getContacts()
        let result = ArrayList<ShareTarget>()
        for (c in contacts) {
            if (c.isSelf) { continue }
            let t = ShareTarget()
            t.peerType = "user"
            t.peerId = c.userId
            t.name = c.getDisplayName()
            t.avatarText = if (c.firstName.size > 0) { c.firstName.toRuneArray()[0].toString() } else { "U" }
            t.avatarColor = 0x317AFF
            result.add(t)
        }
        return result
    }

    /**
     * 合并最近对话和联系人，去重（同一 peer 只保留一次）
     */
    public func getMergedTargetsForShare(limit!: Int32 = 30): ArrayList<ShareTarget> {
        let chats = this.getRecentChatsForShare(limit: limit)
        let contacts = this.getContactsForShare()
        let result = ArrayList<ShareTarget>()
        for (t in chats) {
            result.add(t)
        }
        for (t in contacts) {
            var found = false
            for (r in result) {
                if (r.peerType == "user" && r.peerId == t.peerId) {
                    found = true
                    break
                }
            }
            if (!found) {
                result.add(t)
            }
        }
        return result
    }

    /**
     * 转发消息到多个目标对话
     *
     * @param fromPeerType 源对话类型
     * @param fromPeerId 源对话 ID
     * @param messageIds 要转发的消息 ID 列表
     * @param targets 目标对话列表
     * @return 是否全部成功
     */
    public func forwardToPeers(
        fromPeerType: String,
        fromPeerId: Int64,
        messageIds: ArrayList<Int32>,
        targets: ArrayList<ShareTarget>
    ): Bool {
        if (targets.isEmpty() || messageIds.isEmpty()) {
            return false
        }
        let msgSvc = getRealMessageService()
        var allOk = true
        for (t in targets) {
            let ok = msgSvc.forwardMessages(
                fromPeerType,
                fromPeerId,
                t.peerType,
                t.peerId,
                messageIds
            )
            if (!ok) {
                Hilog.info(0, "CjTelegram", "[ShareControllerService] Forward to ${t.name} failed")
                allOk = false
            }
        }
        return allOk
    }

    /**
     * 发送文本消息到多个目标对话
     *
     * @param message 消息内容
     * @param targets 目标对话列表
     * @return 是否全部成功
     */
    public func sendToPeers(
        message: String,
        targets: ArrayList<ShareTarget>
    ): Bool {
        if (targets.isEmpty() || message.isEmpty()) {
            return false
        }
        let msgSvc = getRealMessageService()
        var allOk = true
        for (t in targets) {
            let res = msgSvc.sendMessage(t.peerType, t.peerId, message)
            if (!res.success) {
                Hilog.info(0, "CjTelegram", "[ShareControllerService] Send to ${t.name} failed")
                allOk = false
            }
        }
        return allOk
    }
}
