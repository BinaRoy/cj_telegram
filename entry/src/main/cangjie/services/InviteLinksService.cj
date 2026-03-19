package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.*
import ohos_app_cangjie_entry.models.InviteLinkData
import std.collection.ArrayList

/**
 * 邀请链接服务（Invite Links Service）
 *
 * 封装邀请链接相关的 TL 方法：
 * - messages.exportChatInvite
 * - messages.getExportedChatInvites
 * - messages.editExportedChatInvite
 * - messages.deleteExportedChatInvite
 * - messages.getChatInviteImporters
 *
 * 复用 RealMessageService 的 buildInputPeer 和解析逻辑。
 */
private var _inviteLinksServiceInstance: Option<InviteLinksService> = None
private var _pendingInviteLinkEdit: String = ""

public func setPendingInviteLinkEdit(link: String): Unit {
    _pendingInviteLinkEdit = link
}

public func getPendingInviteLinkEdit(): String {
    let link = _pendingInviteLinkEdit
    _pendingInviteLinkEdit = ""
    return link
}

public func getInviteLinksService(): InviteLinksService {
    match (_inviteLinksServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = InviteLinksService()
            _inviteLinksServiceInstance = Some(inst)
            return inst
    }
}

public class InviteLinksService {

    /**
     * 创建新的邀请链接（messages.exportChatInvite）
     * @param expireDate Unix 时间戳，0 = 永久
     * @param usageLimit 使用次数限制，0 = 无限
     * @param requestNeeded 是否需要审批
     */
    public func exportChatInvite(
        peerType: String,
        peerId: Int64,
        title!: String = "",
        expireDate!: Int32 = 0,
        usageLimit!: Int32 = 0,
        requestNeeded!: Bool = false
    ): String {
        let msgSvc = getRealMessageService()
        let client = getMTProtoClient()

        let req = MessagesExportChatInvite()
        req.peer = msgSvc.buildInputPeer(peerType, peerId)
        req.title = title
        req.expireDate = expireDate
        req.usageLimit = usageLimit
        req.requestNeeded = requestNeeded

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) {
            return ""
        }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()

        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let _ = d.readInt32()
            let errMsg = d.readString()
            Hilog.info(0, "CjTelegram", "[InviteLinksService] exportChatInvite error: ${errMsg}")
            return ""
        }

        if (constructor == 0x0ab4a819) {
            return parseExportedChatInviteLink(d)
        }
        return ""
    }

    /**
     * 获取邀请链接列表（messages.getExportedChatInvites）
     */
    public func getExportedChatInvites(
        peerType: String,
        peerId: Int64,
        revoked!: Bool = false
    ): ArrayList<InviteLinkData> {
        return getRealMessageService().getExportedChatInvites(peerType, peerId, revoked: revoked)
    }

    /**
     * 编辑邀请链接（messages.editExportedChatInvite）
     * revoked=true 时撤销链接
     */
    public func editExportedChatInvite(
        peerType: String,
        peerId: Int64,
        link: String,
        title!: String = "",
        expireDate!: Int32 = 0,
        usageLimit!: Int32 = 0,
        requestNeeded!: Bool = false,
        revoked!: Bool = false
    ): Bool {
        let msgSvc = getRealMessageService()
        let client = getMTProtoClient()

        let req = MessagesEditExportedChatInvite()
        req.peer = msgSvc.buildInputPeer(peerType, peerId)
        req.link = link
        req.title = title
        req.expireDate = expireDate
        req.usageLimit = usageLimit
        req.requestNeeded = requestNeeded
        req.revoked = revoked

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) { return false }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()

        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let _ = d.readInt32()
            let errMsg = d.readString()
            Hilog.info(0, "CjTelegram", "[InviteLinksService] editExportedChatInvite error: ${errMsg}")
            return false
        }
        return true
    }

    /**
     * 删除邀请链接（messages.deleteExportedChatInvite）
     */
    public func deleteExportedChatInvite(peerType: String, peerId: Int64, link: String): Bool {
        let msgSvc = getRealMessageService()
        let client = getMTProtoClient()

        let req = MessagesDeleteExportedChatInvite()
        req.peer = msgSvc.buildInputPeer(peerType, peerId)
        req.link = link

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 4) { return false }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()

        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let _ = d.readInt32()
            let errMsg = d.readString()
            Hilog.info(0, "CjTelegram", "[InviteLinksService] deleteExportedChatInvite error: %{public}s", [errMsg])
            return false
        }

        if (constructor == 0x997275b5) {
            return true
        }
        return false
    }

    /**
     * 获取通过邀请链接加入的用户（messages.getChatInviteImporters）
     * @return 加入者数量
     */
    public func getChatInviteImporters(
        peerType: String,
        peerId: Int64,
        link!: String = "",
        requested!: Bool = false,
        offsetDate!: Int32 = 0,
        limit!: Int32 = 50
    ): Int32 {
        let msgSvc = getRealMessageService()
        let client = getMTProtoClient()

        let req = MessagesGetChatInviteImporters()
        req.peer = msgSvc.buildInputPeer(peerType, peerId)
        req.link = link
        req.requested = requested
        req.offsetDate = offsetDate
        req.offsetUser = InputPeerEmpty()
        req.limit = limit

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size < 8) { return 0 }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()

        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let _ = d.readInt32()
            let _ = d.readString()
            return 0
        }

        if (constructor == 0x81b6b00a) {
            return d.readInt32()
        }
        return 0
    }

    private func parseExportedChatInviteLink(d: TLDeserializer): String {
        let flags = d.readInt32()
        let link = d.readString()
        let _ = d.readInt64()
        let _ = d.readInt32()
        if ((flags & 16) != 0) { let _ = d.readInt32() }
        if ((flags & 2) != 0) { let _ = d.readInt32() }
        if ((flags & 4) != 0) { let _ = d.readInt32() }
        if ((flags & 8) != 0) { let _ = d.readInt32() }
        if ((flags & 8) != 0) { let _ = d.readInt32() }
        if ((flags & 256) != 0) { let _ = d.readString() }
        return link
    }
}
