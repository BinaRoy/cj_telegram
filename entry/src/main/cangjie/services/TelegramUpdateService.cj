package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.{getMTProtoClient, TLSerializer, HelpAppUpdateResponse}

/**
 * 应用更新检查结果
 * 对应 help.appUpdate 的 UI 友好格式
 */
public class AppUpdateResult {
    public var hasUpdate: Bool = false
    public var version: String = ""
    public var text: String = ""
    public var url: String = ""
    public var blocking: Bool = false
}

/**
 * TelegramUpdateService — 应用更新检查服务
 *
 * 对应 iOS TelegramUpdateUI
 * TL: help.getAppUpdate
 */
public func getTelegramUpdateService(): TelegramUpdateService {
    return TelegramUpdateService()
}

public class TelegramUpdateService {
    /**
     * 检查是否有应用更新
     * @param source 来源标识（如 "settings"）
     * @return 更新信息，无更新时 hasUpdate=false
     */
    public func checkForUpdate(source: String): AppUpdateResult {
        let result = AppUpdateResult()
        try {
            let client = getMTProtoClient()
            let serializer = TLSerializer()
            serializer.writeUInt32(0x522d5a7d)
            serializer.writeString(source)
            let data = client.sendRequest(serializer.getBytes())
            if (data.size >= 4) {
                let tlResp = HelpAppUpdateResponse.deserialize(data)
                result.hasUpdate = tlResp.hasUpdate
                result.version = tlResp.version
                result.text = tlResp.text
                result.url = tlResp.url
                result.blocking = tlResp.blocking
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[TelegramUpdate] checkForUpdate error: ${e}")
        }
        return result
    }
}
