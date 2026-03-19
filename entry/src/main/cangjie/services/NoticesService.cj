package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.{
    getMTProtoClient,
    HelpGetPromoData,
    HelpDismissSuggestion,
    InputPeerEmpty,
    HelpPromoDataResponse,
    TLConstructors,
    TLDeserializer
}

/**
 * NoticesService — 服务器建议/提示服务
 *
 * 对应 iOS TelegramEngineNotices
 * TL: help.getPromoData#c0977421, help.dismissSuggestion#f50dbaa1
 */
public func getNoticesService(): NoticesService {
    return NoticesService()
}

public class NoticesService {
    /**
     * 获取服务器建议数据（pending_suggestions, dismissed_suggestions）
     */
    public func getPromoData(): HelpPromoDataResponse {
        try {
            let client = getMTProtoClient()
            let req = HelpGetPromoData()
            let data = client.sendRequest(req.toBytes())
            return HelpPromoDataResponse.deserialize(data)
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[NoticesService] getPromoData exception: ${e}")
            return HelpPromoDataResponse()
        }
    }

    /**
     * 关闭指定建议（全局建议使用 InputPeerEmpty）
     */
    public func dismissSuggestion(suggestion: String): Bool {
        try {
            let client = getMTProtoClient()
            let req = HelpDismissSuggestion()
            req.peer = InputPeerEmpty()
            req.suggestion = suggestion
            let data = client.sendRequest(req.toBytes())
            if (data.size >= 4) {
                let d = TLDeserializer(data)
                let ctor = d.readUInt32()
                if (ctor == TLConstructors.BOOL_TRUE || ctor == 0x997275b5) { return true }
                if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                    let _ = d.readInt32()
                    let msg = d.readString()
                    Hilog.info(0, "CjTelegram", "[NoticesService] dismissSuggestion RPC error: ${msg}")
                }
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[NoticesService] dismissSuggestion exception: ${e}")
        }
        return false
    }
}
