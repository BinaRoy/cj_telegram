package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.*
import std.collection.ArrayList

/**
 * Passport (SecureId) 服务
 *
 * 封装 Telegram Passport 相关 TL 方法调用
 * 使用 getMTProtoClient() 进行 API 调用
 */
public class SecureIdRequiredType {
    public var typeName: String = ""
    public var isProvided: Bool = false
}

public class SecureIdAuthForm {
    public var botId: Int64 = 0
    public var scope: String = ""
    public var requiredTypes: ArrayList<SecureIdRequiredType> = ArrayList<SecureIdRequiredType>()
    public var privacyPolicyUrl: String = ""
    public var botName: String = ""
}

public class SecureValueModel {
    public var typeName: String = ""
    public var hash: Array<Byte> = Array<Byte>(0, repeat: 0)
}

public class SentCodeModel {
    public var phoneCodeHash: String = ""
    public var codeType: String = ""
    public var timeout: Int32 = 0
}

public class SentEmailCodeModel {
    public var length: Int32 = 0
}

private var _passportServiceInstance: Option<PassportService> = None
private var _pendingDocumentType: String = "passport"

public func setPendingPassportDocumentType(typeName: String): Unit {
    _pendingDocumentType = typeName
}

public func getPendingPassportDocumentType(): String {
    return _pendingDocumentType
}

public func getPassportService(): PassportService {
    match (_passportServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = PassportService()
            _passportServiceInstance = Some(inst)
            return inst
    }
}

public class PassportService {

    /**
     * account.getAuthorizationForm — 获取 SecureId 授权表单
     */
    public func getSecureIdAuthForm(botId: Int64, scope: String, publicKey: String): Option<SecureIdAuthForm> {
        let client = getMTProtoClient()
        let req = AccountGetAuthorizationForm()
        req.botId = botId
        req.scope = scope
        req.publicKey = publicKey
        let data = client.sendRequest(req.toBytes())
        if (data.size == 0) {
            return None
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            let _ = d.readInt32()
            let _ = d.readString()
            return None
        }
        return parseSecureIdAuthForm(ctor, d)
    }

    private func parseSecureIdAuthForm(ctor: UInt32, d: TLDeserializer): Option<SecureIdAuthForm> {
        if (ctor != 0xad2e1cd8) {
            return None
        }
        let r = SecureIdAuthForm()
        let flags = d.readInt32()
        let reqCount = d.readInt32()
        for (_i in 0..Int64(reqCount)) {
            let reqType = SecureIdRequiredType()
            let reqCtor = d.readUInt32()
            reqType.typeName = secureRequiredTypeName(reqCtor)
            r.requiredTypes.add(reqType)
        }
        let valuesCount = d.readInt32()
        for (_i in 0..Int64(valuesCount)) {
            skipSecureValue(d)
        }
        let errorsCount = d.readInt32()
        for (_i in 0..Int64(errorsCount)) {
            skipSecureValueError(d)
        }
        let usersCount = d.readInt32()
        for (_i in 0..Int64(usersCount)) {
            let _ = UserResponse.deserializeBoxed(d)
        }
        if ((flags & 1) != 0) {
            r.privacyPolicyUrl = d.readString()
        }
        return Some(r)
    }

    private func secureRequiredTypeName(ctor: UInt32): String {
        if (ctor == 0x9d2a81e3) { return "personal_details" }
        if (ctor == 0x3dac6a00) { return "passport" }
        if (ctor == 0x06e42544) { return "driver_license" }
        if (ctor == 0xa0d0744b) { return "identity_card" }
        if (ctor == 0xcbe31e26) { return "address" }
        if (ctor == 0xb320aadb) { return "phone" }
        if (ctor == 0x8e3ca7ee) { return "email" }
        return "unknown"
    }

    private func skipSecureValue(d: TLDeserializer): Unit {
        let ctor = d.readUInt32()
        if (ctor == 0x187fa0ca) {
            let flags = d.readInt32()
            let _ = d.readUInt32()
            if ((flags & 1) != 0) { skipSecureData(d) }
            if ((flags & 2) != 0) { skipSecureFile(d) }
            if ((flags & 4) != 0) { skipSecureFile(d) }
            if ((flags & 8) != 0) { skipSecureFile(d) }
            if ((flags & 64) != 0) {
                let n = d.readInt32()
                for (_j in 0..Int64(n)) { skipSecureFile(d) }
            }
            if ((flags & 16) != 0) {
                let n = d.readInt32()
                for (_j in 0..Int64(n)) { skipSecureFile(d) }
            }
            if ((flags & 32) != 0) { skipSecurePlainData(d) }
            let _ = d.readBytes()
        }
    }

    private func skipSecureData(d: TLDeserializer): Unit {
        let _ = d.readBytes()
        let _ = d.readBytes()
    }

    private func skipSecureFile(d: TLDeserializer): Unit {
        let _ = d.readUInt32()
        let _ = d.readInt64()
        let _ = d.readInt32()
        let _ = d.readInt32()
    }

    private func skipSecurePlainData(d: TLDeserializer): Unit {
        let _ = d.readUInt32()
        let _ = d.readString()
        let _ = d.readString()
    }

    private func skipSecureValueError(d: TLDeserializer): Unit {
        let _ = d.readUInt32()
        let _ = d.readString()
        let _ = d.readString()
    }

    private func skipSecureRequiredType(d: TLDeserializer): Unit {
        let ctor = d.readUInt32()
        if (ctor == 0x829d99da) {
            let _ = d.readInt32()
            let _ = d.readUInt32()
        } else if (ctor == 0x27477b4a) {
            let n = d.readInt32()
            for (_i in 0..Int64(n)) {
                skipSecureRequiredType(d)
            }
        }
    }

    /**
     * account.acceptAuthorization — 提交 SecureId 授权
     */
    public func acceptSecureIdAuth(botId: Int64, scope: String, publicKey: String, credentials: Array<Byte>, valueHashes: Array<Byte>): Bool {
        let client = getMTProtoClient()
        let req = AccountAcceptAuthorization()
        req.botId = botId
        req.scope = scope
        req.publicKey = publicKey
        req.valueHashesBytes = valueHashes
        req.credentialsBytes = credentials
        let data = client.sendRequest(req.toBytes())
        if (data.size == 0) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return false
        }
        return ctor == 0x997275b5
    }

    /**
     * account.getSecureValue — 获取已保存的 SecureValue
     */
    public func getSecureValues(types: ArrayList<TLObject>): ArrayList<SecureValueModel> {
        let result = ArrayList<SecureValueModel>()
        let client = getMTProtoClient()
        let req = AccountGetSecureValue()
        req.typeObjects = types
        let data = client.sendRequest(req.toBytes())
        if (data.size == 0) {
            return result
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return result
        }
        if (ctor == TLConstructors.VECTOR) {
            let n = d.readInt32()
            for (_i in 0..Int64(n)) {
                let sv = SecureValueModel()
                let svCtor = d.readUInt32()
                if (svCtor == 0x187fa0ca) {
                    let flags = d.readInt32()
                    let typeCtor = d.readUInt32()
                    sv.typeName = secureRequiredTypeName(typeCtor)
                    if ((flags & 1) != 0) { skipSecureData(d) }
                    if ((flags & 2) != 0) { skipSecureFile(d) }
                    if ((flags & 4) != 0) { skipSecureFile(d) }
                    if ((flags & 8) != 0) { skipSecureFile(d) }
                    if ((flags & 64) != 0) {
                        let nn = d.readInt32()
                        for (_j in 0..Int64(nn)) { skipSecureFile(d) }
                    }
                    if ((flags & 16) != 0) {
                        let nn = d.readInt32()
                        for (_j in 0..Int64(nn)) { skipSecureFile(d) }
                    }
                    if ((flags & 32) != 0) { skipSecurePlainData(d) }
                    sv.hash = d.readBytes()
                }
                result.add(sv)
            }
        }
        return result
    }

    /**
     * account.saveSecureValue — 保存 SecureValue
     */
    public func saveSecureValue(value: Array<Byte>, secureSecretId: Int64): Option<SecureValueModel> {
        let client = getMTProtoClient()
        let req = AccountSaveSecureValue()
        req.valueBytes = value
        req.secureSecretId = secureSecretId
        let data = client.sendRequest(req.toBytes())
        if (data.size == 0) {
            return None
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return None
        }
        let r = SecureValueModel()
        if (ctor == 0x187fa0ca) {
            let flags = d.readInt32()
            let _ = d.readUInt32()
            if ((flags & 1) != 0) { skipSecureData(d) }
            if ((flags & 2) != 0) { skipSecureFile(d) }
            if ((flags & 4) != 0) { skipSecureFile(d) }
            if ((flags & 8) != 0) { skipSecureFile(d) }
            if ((flags & 64) != 0) {
                let n = d.readInt32()
                for (_j in 0..Int64(n)) { skipSecureFile(d) }
            }
            if ((flags & 16) != 0) {
                let n = d.readInt32()
                for (_j in 0..Int64(n)) { skipSecureFile(d) }
            }
            if ((flags & 32) != 0) { skipSecurePlainData(d) }
            r.hash = d.readBytes()
        }
        return Some(r)
    }

    /**
     * account.deleteSecureValue — 删除 SecureValue
     */
    public func deleteSecureValue(types: ArrayList<TLObject>): Unit {
        let client = getMTProtoClient()
        let req = AccountDeleteSecureValue()
        req.typeObjects = types
        let _ = client.sendRequest(req.toBytes())
    }

    /**
     * account.sendVerifyPhoneCode — 发送手机验证码 (Passport)
     */
    public func sendVerifyPhoneCode(phoneNumber: String): Option<SentCodeModel> {
        let client = getMTProtoClient()
        let req = AccountSendVerifyPhoneCode()
        req.phoneNumber = phoneNumber
        let data = client.sendRequest(req.toBytes())
        if (data.size == 0) {
            return None
        }
        let sentCode = AuthSentCodeResponse.deserialize(data)
        let r = SentCodeModel()
        r.phoneCodeHash = sentCode.phoneCodeHash
        r.timeout = sentCode.timeout
        return Some(r)
    }

    /**
     * account.verifyPhone — 确认手机验证码
     */
    public func confirmVerifyPhone(phoneCodeHash: String, code: String, phoneNumber: String): Bool {
        let client = getMTProtoClient()
        let req = AccountVerifyPhone()
        req.phoneNumber = phoneNumber
        req.phoneCodeHash = phoneCodeHash
        req.phoneCode = code
        let data = client.sendRequest(req.toBytes())
        if (data.size == 0) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return false
        }
        return ctor == 0x997275b5
    }

    /**
     * account.sendVerifyEmailCode — 发送邮箱验证码 (Passport)
     */
    public func sendVerifyEmailCode(email: String): Option<SentEmailCodeModel> {
        let client = getMTProtoClient()
        let req = AccountSendVerifyEmailCode()
        req.email = email
        let data = client.sendRequest(req.toBytes())
        if (data.size == 0) {
            return None
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return None
        }
        let r = SentEmailCodeModel()
        if (ctor == 0x4b3e4e4a) {
            r.length = d.readInt32()
        }
        return Some(r)
    }

    /**
     * account.verifyEmail — 确认邮箱验证码
     */
    public func confirmVerifyEmail(email: String, code: String): Bool {
        let client = getMTProtoClient()
        let req = AccountVerifyEmail()
        req.code = code
        let data = client.sendRequest(req.toBytes())
        if (data.size == 0) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return false
        }
        return ctor == 0x2b96cd1b || ctor == 0xe1bb0d61
    }
}
