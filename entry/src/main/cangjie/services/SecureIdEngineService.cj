package ohos_app_cangjie_entry.services

import ohos_app_cangjie_entry.core.mtproto.*
import std.collection.ArrayList

/**
 * SecureIdEngineService — Passport/SecureID 引擎门面
 *
 * 管理 Telegram Passport (身份验证) 相关操作。
 * TL 方法：account.getSecureValue, account.saveSecureValue, account.getAuthorizationForm
 *
 * 委托 PassportService 执行实际 TL 调用，提供统一的 "engine" 命名层。
 * PassportPage、PassportDocumentPage 等 UI 可通过 getPassportService() 或本服务访问。
 */
public class SecureIdEngineService {
    private let passportService = getPassportService()

    /**
     * account.getAuthorizationForm — 获取 SecureId 授权表单
     */
    public func getAuthorizationForm(botId: Int64, scope: String, publicKey: String): Option<SecureIdAuthForm> {
        return this.passportService.getSecureIdAuthForm(botId, scope, publicKey)
    }

    /**
     * account.getSecureValue — 获取已保存的 SecureValue
     */
    public func getSecureValues(types: ArrayList<TLObject>): ArrayList<SecureValueModel> {
        return this.passportService.getSecureValues(types)
    }

    /**
     * account.saveSecureValue — 保存 SecureValue
     */
    public func saveSecureValue(value: Array<Byte>, secureSecretId: Int64): Option<SecureValueModel> {
        return this.passportService.saveSecureValue(value, secureSecretId)
    }

    /**
     * account.acceptAuthorization — 提交 SecureId 授权
     */
    public func acceptAuthorization(botId: Int64, scope: String, publicKey: String, credentials: Array<Byte>, valueHashes: Array<Byte>): Bool {
        return this.passportService.acceptSecureIdAuth(botId, scope, publicKey, credentials, valueHashes)
    }

    /**
     * account.deleteSecureValue — 删除 SecureValue
     */
    public func deleteSecureValue(types: ArrayList<TLObject>): Unit {
        this.passportService.deleteSecureValue(types)
    }

    /**
     * account.sendVerifyPhoneCode — 发送手机验证码 (Passport)
     */
    public func sendVerifyPhoneCode(phoneNumber: String): Option<SentCodeModel> {
        return this.passportService.sendVerifyPhoneCode(phoneNumber)
    }

    /**
     * account.verifyPhone — 确认手机验证码
     */
    public func confirmVerifyPhone(phoneCodeHash: String, code: String, phoneNumber: String): Bool {
        return this.passportService.confirmVerifyPhone(phoneCodeHash, code, phoneNumber)
    }

    /**
     * account.sendVerifyEmailCode — 发送邮箱验证码 (Passport)
     */
    public func sendVerifyEmailCode(email: String): Option<SentEmailCodeModel> {
        return this.passportService.sendVerifyEmailCode(email)
    }

    /**
     * account.verifyEmail — 确认邮箱验证码
     */
    public func confirmVerifyEmail(email: String, code: String): Bool {
        return this.passportService.confirmVerifyEmail(email, code)
    }
}

private var _secureIdEngineInstance: Option<SecureIdEngineService> = None

public func getSecureIdEngineService(): SecureIdEngineService {
    match (_secureIdEngineInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = SecureIdEngineService()
            _secureIdEngineInstance = Some(inst)
            return inst
    }
}
