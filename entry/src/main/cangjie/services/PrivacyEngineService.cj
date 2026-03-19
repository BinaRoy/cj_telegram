package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.{
    getMTProtoClient,
    AccountGetPrivacy,
    AccountSetPrivacy,
    ContactsGetBlocked,
    TLDeserializer,
    TLConstructors
}

/**
 * Privacy Engine Service — 隐私设置管理
 *
 * 封装 account.getPrivacy、account.setPrivacy、contacts.getBlocked
 * TL: account.getPrivacy#dadbc950, account.setPrivacy#c9f81ce8
 *
 * Privacy key constructors (InputPrivacyKey):
 *   inputPrivacyKeyPhoneNumber#0352dafa
 *   inputPrivacyKeyStatusTimestamp#4f96cb18 (Last Seen)
 *   inputPrivacyKeyProfilePhoto#5719bacc
 *   inputPrivacyKeyForwards#a4dd4c08
 *   inputPrivacyKeyChatInvite#bdfb0426 (Groups)
 *   inputPrivacyKeyPhoneCall#fabadc5f (Calls)
 *   inputPrivacyKeyVoiceMessages#aee69d68
 *
 * Privacy values: "everybody" | "contacts" | "nobody"
 */
public func getPrivacyEngineService(): PrivacyEngineService {
    return PrivacyEngineService()
}

public class PrivacyEngineService {

    // Privacy key constructors
    public static let KEY_PHONE_NUMBER: UInt32 = 0x0352dafa
    public static let KEY_LAST_SEEN: UInt32 = 0x4f96cb18
    public static let KEY_PROFILE_PHOTO: UInt32 = 0x5719bacc
    public static let KEY_FORWARDS: UInt32 = 0xa4dd4c08
    public static let KEY_GROUPS: UInt32 = 0xbdfb0426
    public static let KEY_CALLS: UInt32 = 0xfabadc5f
    public static let KEY_VOICE_MESSAGES: UInt32 = 0xaee69d68

    /**
     * 获取指定隐私键的当前值
     * @return "everybody" | "contacts" | "nobody"，失败时返回 "everybody"
     */
    public func getPrivacy(keyConstructor: UInt32): String {
        try {
            let client = getMTProtoClient()
            let req = AccountGetPrivacy()
            req.keyConstructor = keyConstructor
            let data = client.sendRequest(req.toBytes())
            return this.parsePrivacyRules(data)
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[PrivacyEngine] getPrivacy error: ${e}")
            return "everybody"
        }
    }

    /**
     * 设置指定隐私键的值
     * @param value "everybody" | "contacts" | "nobody"
     * @return 服务器确认后的实际值，失败时返回重新拉取的值
     */
    public func setPrivacy(keyConstructor: UInt32, value: String): String {
        try {
            let client = getMTProtoClient()
            let req = AccountSetPrivacy()
            req.keyConstructor = keyConstructor
            req.ruleConstructor = this.privacyToRule(value)
            let responseData = client.sendRequest(req.toBytes())
            if (responseData.size >= 4) {
                let d = TLDeserializer(responseData)
                let ctor = d.readUInt32()
                if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                    let errorCode = d.readInt32()
                    let errorMsg = d.readString()
                    Hilog.info(0, "CjTelegram", "[PrivacyEngine] setPrivacy RPC error: ${errorCode} ${errorMsg}")
                    return this.getPrivacy(keyConstructor)
                }
                Hilog.info(0, "CjTelegram", "[PrivacyEngine] Updated key 0x${keyConstructor} to ${value}")
                return this.getPrivacy(keyConstructor)
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[PrivacyEngine] setPrivacy error: ${e}")
        }
        return this.getPrivacy(keyConstructor)
    }

    /**
     * 获取黑名单用户数量
     */
    public func getBlockedCount(): Int32 {
        try {
            let client = getMTProtoClient()
            let req = ContactsGetBlocked()
            req.offset = 0
            req.limit = 1
            let data = client.sendRequest(req.toBytes())
            return this.parseBlockedCount(data)
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[PrivacyEngine] getBlockedCount error: ${e}")
            return 0
        }
    }

    /**
     * 解析 account.privacyRules#50a04e45
     * PrivacyRule: privacyValueAllowAll#65427b82 | privacyValueAllowContacts#fffe1bac | privacyValueDisallowAll#8b73e763
     */
    private func parsePrivacyRules(data: Array<Byte>): String {
        if (data.size < 8) { return "everybody" }
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor == 0x50a04e45) {
            let vecConst = d.readUInt32()
            let count = d.readInt32()
            if (count > 0) {
                let ruleConstructor = d.readUInt32()
                if (ruleConstructor == 0x65427b82) { return "everybody" }
                if (ruleConstructor == 0xfffe1bac) { return "contacts" }
                if (ruleConstructor == 0x8b73e763) { return "nobody" }
            }
        }
        return "everybody"
    }

    /**
     * 解析 contacts.blocked / contacts.blockedSlice
     */
    private func parseBlockedCount(data: Array<Byte>): Int32 {
        if (data.size < 8) { return 0 }
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor == 0xe1664194) {
            return d.readInt32()
        }
        if (constructor == 0x0ade1591) {
            let vecConst = d.readUInt32()
            return d.readInt32()
        }
        return 0
    }

    /**
     * 将 UI 值转为 InputPrivacyRule constructor
     */
    private func privacyToRule(value: String): UInt32 {
        if (value == "everybody") { return 0x184b35ce }
        if (value == "contacts") { return 0x0d09e07b }
        return 0xd66b66c9
    }
}
