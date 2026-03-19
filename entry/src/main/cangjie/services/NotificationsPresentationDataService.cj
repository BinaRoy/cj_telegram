package ohos_app_cangjie_entry.services

import ohos_app_cangjie_entry.core.mtproto.getMTProtoClient
import ohos_app_cangjie_entry.core.mtproto.{AccountGetNotifySettings, TLDeserializer, TLConstructors}

/**
 * NotificationsPresentationData — 对应 iOS 结构体
 * applicationLockedMessageString: 锁屏时显示的消息
 * incomingCallString: 来电时显示的字符串
 */
public class NotificationsPresentationData {
    public var applicationLockedMessageString: String = "You have a new message"
    public var incomingCallString: String = "Incoming call"
}

/**
 * 生成 notificationsPresentationData 存储路径
 * 对应 iOS notificationsPresentationDataPath(rootPath:)
 */
public func notificationsPresentationDataPath(rootPath: String): String {
    return rootPath + "/notificationsPresentationData.json"
}

/**
 * 通知预览设置（用于 NotificationsPresentationDataComponent）
 */
public class NotifyPreviewSettings {
    public var showPreviews: Bool = true
}

/**
 * NotificationsPresentationDataService — 通知预览数据服务
 *
 * 对应 iOS NotificationsPresentationData + 通知设置预览
 * 提供 applicationLockedMessageString、incomingCallString、路径生成
 */
public func getNotificationsPresentationDataService(): NotificationsPresentationDataService {
    return NotificationsPresentationDataService()
}

public class NotificationsPresentationDataService {
    /**
     * 获取指定类型的通知设置（用于预览）
     */
    public func getNotifySettings(peerType: String): NotifyPreviewSettings {
        let result = NotifyPreviewSettings()
        try {
            let client = getMTProtoClient()
            let req = AccountGetNotifySettings()
            req.peerType = peerType
            let data = client.sendRequest(req.toBytes())
            if (data.size >= 8) {
                let d = TLDeserializer(data)
                let ctor = d.readUInt32()
                if (ctor == 0x99622c0c) {
                    let flags = d.readInt32()
                    if ((flags & 1) != 0) {
                        let b = d.readUInt32()
                        result.showPreviews = (b == 0x997275b5)
                    }
                }
            }
        } catch (_e: Exception) {}
        return result
    }

    /**
     * 格式化通知标题
     */
    public func formatNotificationTitle(peerName: String, _: String): String {
        if (peerName.size > 0) {
            return peerName
        }
        return "Telegram"
    }

    /**
     * 格式化通知正文
     */
    public func formatNotificationBody(peerName: String, messageText: String, showPreviews: Bool): String {
        if (showPreviews && messageText.size > 0) {
            return messageText
        }
        if (peerName.size > 0) {
            return "New message from " + peerName
        }
        return "New message"
    }

    /**
     * 获取 NotificationsPresentationData（对应 iOS 2 个字符串属性）
     */
    public func getPresentationData(): NotificationsPresentationData {
        let d = NotificationsPresentationData()
        d.applicationLockedMessageString = "You have a new message"
        d.incomingCallString = "Incoming call"
        return d
    }
}
