package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.*
import std.collection.ArrayList

/**
 * ResolveService — TelegramEngine.Resolve 解析引擎
 *
 * 对应 iOS TelegramEngine.Resolve
 * 封装 username、deep link、phone 解析的 TL 方法
 *
 * TL 方法：
 * - contacts.resolveUsername
 * - help.getDeepLinkInfo
 *
 * 复用 ContactsService.resolveUsername，扩展 getDeepLinkInfo、resolvePhoneNumber
 */
private var _resolveServiceInstance: Option<ResolveService> = None

public func getResolveService(): ResolveService {
    match (_resolveServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = ResolveService()
            _resolveServiceInstance = Some(inst)
            return inst
    }
}

/**
 * 解析结果：peer 类型 + ID + accessHash
 */
public class ResolvedPeer {
    public var peerType: String = ""
    public var peerId: Int64 = 0
    public var accessHash: Int64 = 0
}

/**
 * Deep link 解析结果
 */
public class DeepLinkInfo {
    public var message: String = ""
    public var updateApp: Bool = false
}

public class ResolveService {
    private let contactsService = getContactsService()
    private let realContactService = getRealContactService()

    /**
     * 解析用户名（contacts.resolveUsername）
     * 复用 ContactsService.resolveUsername
     */
    public func resolveUsername(username: String): Option<ContactDisplayData> {
        return this.contactsService.resolveUsername(username)
    }

    /**
     * 按名称解析 peer，返回 peer 类型 + ID + accessHash
     * 支持 user、chat、channel
     */
    public func resolvePeerByName(username: String): Option<ResolvedPeer> {
        Hilog.info(0, "CjTelegram", "[ResolveService] resolvePeerByName: ${username}")
        let client = getMTProtoClient()

        let req = ContactsResolveUsername()
        req.username = username

        let responseData = client.sendRequest(req.toBytes())

        if (responseData.size == 0) {
            return None
        }

        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                return None
            }
        }

        let response = ContactsResolvedPeerResponse.deserialize(responseData)
        let peer = ResolvedPeer()
        peer.peerType = response.peer.type_
        peer.peerId = response.peer.id

        if (response.peer.type_ == "user") {
            for (user in response.users) {
                if (user.id == response.peer.id) {
                    peer.accessHash = user.accessHash
                    let msgService = getRealMessageService()
                    if (user.accessHash != 0) {
                        msgService.cacheUserAccessHash(user.id, user.accessHash)
                    }
                    return Some(peer)
                }
            }
        } else if (response.peer.type_ == "chat" || response.peer.type_ == "channel") {
            for (chat in response.chats) {
                if (chat.id == response.peer.id) {
                    peer.accessHash = chat.accessHash
                    return Some(peer)
                }
            }
        }

        return Some(peer)
    }

    /**
     * 解析 t.me/ 等 deep link 路径（help.getDeepLinkInfo）
     */
    public func resolveDeepLink(path: String): Option<DeepLinkInfo> {
        Hilog.info(0, "CjTelegram", "[ResolveService] resolveDeepLink: ${path}")
        let client = getMTProtoClient()

        let req = HelpGetDeepLinkInfo()
        req.path = path

        let responseData = client.sendRequest(req.toBytes())

        if (responseData.size == 0) {
            return None
        }

        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                return None
            }
        }

        match (DeepLinkInfoResponse.deserialize(responseData)) {
            case Some(info) =>
                let result = DeepLinkInfo()
                result.message = info.message
                result.updateApp = info.updateApp
                return Some(result)
            case None => return None
        }
    }

    /**
     * 通过手机号解析用户（contacts.importContacts）
     * 复用 RealContactService.importContact
     */
    public func resolvePhoneNumber(phone: String): Option<ContactDisplayData> {
        return this.realContactService.importContact(phone, "", "")
    }
}
