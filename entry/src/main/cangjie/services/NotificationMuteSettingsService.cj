package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import std.time.DateTime
import ohos_app_cangjie_entry.core.mtproto.{
    getMTProtoClient,
    AccountUpdatePeerNotifySettings,
    InputPeerUser,
    TLDeserializer,
    TLConstructors,
    TLSerializer
}

/**
 * 通知声音设置（对应 iOS NotificationSoundSettings）
 * DEFERRED: value (PeerMessageSound?) — iOS 使用 TelegramPresentationData 本地化。
 * OHOS 暂无等效 peer message sound API，仅保留结构占位。
 */
public class NotificationSoundSettings {
    public var hasCustomSound: Bool = false
}

/**
 * 通知静音设置服务（Phase NMUTE）
 *
 * 封装 account.getNotifySettings、account.updateNotifySettings
 * 对应 iOS NotificationMuteSettingsController: enable, 1h, 2d, disable
 *
 * mute_until 语义:
 *   - 0: 取消静音 (enable)
 *   - 2147483647 (Int32.max): 永久静音 (disable)
 *   - Unix 时间戳: 静音至该时间点 (interval)
 */
public func getNotificationMuteSettingsService(): NotificationMuteSettingsService {
    return NotificationMuteSettingsService()
}

public class NotificationMuteSettingsService {
    /**
     * 获取指定用户的通知设置
     * @return muteUntil: 0=未静音, 2147483647=永久静音, 其他=静音至该 Unix 时间戳
     */
    public func getNotifySettings(userId: Int64): Int32 {
        let msgService = getRealMessageService()
        let accessHash = msgService.getAccessHashForUser(userId)
        return this.getNotifySettingsWithHash(userId, accessHash)
    }

    /**
     * 使用 accessHash 获取通知设置（当已有 accessHash 时避免重复查询）
     */
    public func getNotifySettingsWithHash(userId: Int64, accessHash: Int64): Int32 {
        try {
            let client = getMTProtoClient()
            let serializer = TLSerializer()
            serializer.writeUInt32(0x12b3ad31)
            serializer.writeUInt32(0xb8bc5b0c)
            serializer.writeUInt32(0xdde8a54c)
            serializer.writeInt64(userId)
            serializer.writeInt64(accessHash)
            let responseData = client.sendRequest(serializer.getBytes())
            if (responseData.size >= 4) {
                let d = TLDeserializer(responseData)
                let ctor = d.readUInt32()
                if (ctor == 0x99622c0c) {
                    let flags = d.readInt32()
                    if ((flags & 1) != 0) { let _ = d.readUInt32() }
                    if ((flags & 2) != 0) { let _ = d.readUInt32() }
                    if ((flags & 4) != 0) {
                        return d.readInt32()
                    }
                    return 0
                } else if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                    let errorCode = d.readInt32()
                    let errorMsg = d.readString()
                    Hilog.info(0, "CjTelegram", "[NMuteService] getNotifySettings error: ${errorCode} ${errorMsg}")
                }
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[NMuteService] getNotifySettings exception: ${e}")
        }
        return 0
    }

    /**
     * 更新指定用户的静音设置
     * @param muteUntil 0=取消静音, 2147483647=永久静音, Unix 时间戳=静音至该时间
     * @return 是否成功
     */
    public func updateNotifySettings(userId: Int64, muteUntil: Int32): Bool {
        let msgService = getRealMessageService()
        let accessHash = msgService.getAccessHashForUser(userId)
        return this.updateNotifySettingsWithHash(userId, accessHash, muteUntil)
    }

    /**
     * 使用 accessHash 更新静音设置
     */
    public func updateNotifySettingsWithHash(userId: Int64, accessHash: Int64, muteUntil: Int32): Bool {
        try {
            let client = getMTProtoClient()
            let peer = InputPeerUser()
            peer.userId = userId
            peer.accessHash = accessHash
            let req = AccountUpdatePeerNotifySettings()
            req.peer = peer
            req.muteUntil = muteUntil
            req.showPreviews = muteUntil == 0
            req.silent = muteUntil != 0
            let responseData = client.sendRequest(req.toBytes())
            if (responseData.size >= 4) {
                let d = TLDeserializer(responseData)
                let ctor = d.readUInt32()
                if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                    let errorCode = d.readInt32()
                    let errorMsg = d.readString()
                    Hilog.info(0, "CjTelegram", "[NMuteService] updateNotifySettings error: ${errorCode} ${errorMsg}")
                    return false
                }
                Hilog.info(0, "CjTelegram", "[NMuteService] Updated mute for user ${userId}: muteUntil=${muteUntil}")
                return true
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[NMuteService] updateNotifySettings exception: ${e}")
        }
        return false
    }

    /**
     * 计算静音时长对应的 muteUntil 值
     * @param seconds 静音秒数，0=取消静音
     * @return muteUntil 值
     */
    public func muteUntilForDuration(seconds: Int64): Int32 {
        if (seconds <= 0) { return 0 }
        let nowSec = DateTime.now().toUnixTimeStamp().toMilliseconds() / 1000
        let target = nowSec + seconds
        if (target >= 2147483647) { return 2147483647 }
        return Int32(target)
    }
}
