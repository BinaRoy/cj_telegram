package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.{
    getMTProtoClient,
    PaymentsAssignAppStoreTransaction,
    InputStorePaymentPremiumSubscription,
    TLDeserializer,
    TLConstructors
}

/**
 * 应用内购买服务 (In-App Purchase Manager Service)
 *
 * 封装 payments.assignAppStoreTransaction TL 方法
 * 调用链: Service → MTProtoClient.sendRequest()
 *
 * 对应 iOS InAppPurchaseManager: engine.payments.sendAppStoreReceipt
 * 鸿蒙侧: 收据数据来自华为 IAP SDK，通过本服务提交至 Telegram 服务器
 */
private var _iapServiceInstance: Option<InAppPurchaseManagerService> = None

public func getInAppPurchaseManagerService(): InAppPurchaseManagerService {
    match (_iapServiceInstance) {
        case Some(s) => s
        case None =>
            let s = InAppPurchaseManagerService()
            _iapServiceInstance = Some(s)
            s
    }
}

public class InAppPurchaseManagerService {

    /**
     * 向 Telegram 服务器提交 App Store 收据
     * @param receipt 收据字节数据（iOS: App Store receipt, 鸿蒙: 华为 IAP 收据）
     * @param purpose "subscription" | "restore" | "upgrade"
     * @return true 成功, false 失败
     */
    public func sendAppStoreReceipt(receipt: Array<Byte>, purpose: String): Bool {
        if (receipt.size == 0) {
            Hilog.info(0, "CjTelegram", "[IAP] sendAppStoreReceipt: receipt empty")
            return false
        }
        try {
            let purposeObj = InputStorePaymentPremiumSubscription()
            if (purpose == "restore") {
                purposeObj.restore = true
            } else if (purpose == "upgrade") {
                purposeObj.upgrade = true
            }
            let req = PaymentsAssignAppStoreTransaction()
            req.receipt = receipt
            req.purpose = purposeObj
            let client = getMTProtoClient()
            let responseData = client.sendRequest(req.toBytes())
            if (responseData.size >= 4) {
                let d = TLDeserializer(responseData)
                let ctor = d.readUInt32()
                if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                    let _ = d.readInt32()
                    let _ = d.readString()
                    Hilog.info(0, "CjTelegram", "[IAP] sendAppStoreReceipt RPC error")
                    return false
                }
                Hilog.info(0, "CjTelegram", "[IAP] sendAppStoreReceipt success")
                return true
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[IAP] sendAppStoreReceipt exception")
        }
        return false
    }
}
