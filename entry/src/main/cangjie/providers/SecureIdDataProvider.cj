package ohos_app_cangjie_entry.providers

import ohos_app_cangjie_entry.services.{getSecureIdEngineService, SecureIdAuthForm, SecureValueModel, SentCodeModel, SentEmailCodeModel}
import ohos_app_cangjie_entry.core.mtproto.*
import std.collection.ArrayList

/**
 * SecureIdDataProvider — 将 SecureId API 数据转为 UI 可用的 ViewModel
 *
 * 对应 iOS TelegramEngine SecureId 的 UI 层适配
 * 职责：
 * - 委托 SecureIdEngineService 执行 TL 调用
 * - 将授权表单、SecureValue 等转为 UI 可消费的格式
 * - 提供文档类型显示名、图标等辅助方法
 */
public class SecureIdDataProvider {
    private let engineService = getSecureIdEngineService()

    /**
     * 获取授权表单（供 PassportPage 等使用）
     */
    public func getAuthorizationForm(botId: Int64, scope: String, publicKey: String): Option<SecureIdAuthForm> {
        return this.engineService.getAuthorizationForm(botId, scope, publicKey)
    }

    /**
     * 根据类型名列表获取已保存的 SecureValue
     * 将 typeName 转为 TL SecureValueType 对象后调用 account.getSecureValue
     */
    public func getSecureValuesByTypeNames(typeNames: ArrayList<String>): ArrayList<SecureValueModel> {
        let types = ArrayList<TLObject>()
        for (name in typeNames) {
            match (this.typeNameToTLObject(name)) {
                case Some(t) => types.add(t)
                case None => ()
            }
        }
        if (types.size == 0) {
            return ArrayList<SecureValueModel>()
        }
        return this.engineService.getSecureValues(types)
    }

    /**
     * 保存 SecureValue
     */
    public func saveSecureValue(value: Array<Byte>, secureSecretId: Int64): Option<SecureValueModel> {
        return this.engineService.saveSecureValue(value, secureSecretId)
    }

    /**
     * 提交授权
     */
    public func acceptAuthorization(botId: Int64, scope: String, publicKey: String, credentials: Array<Byte>, valueHashes: Array<Byte>): Bool {
        return this.engineService.acceptAuthorization(botId, scope, publicKey, credentials, valueHashes)
    }

    /**
     * 删除指定类型的 SecureValue
     */
    public func deleteSecureValuesByTypeNames(typeNames: ArrayList<String>): Unit {
        let types = ArrayList<TLObject>()
        for (name in typeNames) {
            match (this.typeNameToTLObject(name)) {
                case Some(t) => types.add(t)
                case None => ()
            }
        }
        if (types.size > 0) {
            this.engineService.deleteSecureValue(types)
        }
    }

    /**
     * 发送手机验证码
     */
    public func sendVerifyPhoneCode(phoneNumber: String): Option<SentCodeModel> {
        return this.engineService.sendVerifyPhoneCode(phoneNumber)
    }

    /**
     * 确认手机验证码
     */
    public func confirmVerifyPhone(phoneCodeHash: String, code: String, phoneNumber: String): Bool {
        return this.engineService.confirmVerifyPhone(phoneCodeHash, code, phoneNumber)
    }

    /**
     * 发送邮箱验证码
     */
    public func sendVerifyEmailCode(email: String): Option<SentEmailCodeModel> {
        return this.engineService.sendVerifyEmailCode(email)
    }

    /**
     * 确认邮箱验证码
     */
    public func confirmVerifyEmail(email: String, code: String): Bool {
        return this.engineService.confirmVerifyEmail(email, code)
    }

    /**
     * 文档类型显示名（供 UI 展示）
     */
    public func getTypeDisplayName(typeName: String): String {
        if (typeName == "personal_details") { return "Personal Details" }
        if (typeName == "passport") { return "Passport" }
        if (typeName == "driver_license") { return "Driver License" }
        if (typeName == "identity_card") { return "Identity Card" }
        if (typeName == "address") { return "Address" }
        if (typeName == "phone") { return "Phone" }
        if (typeName == "email") { return "Email" }
        return typeName
    }

    /**
     * 文档类型图标（供 UI 展示）
     */
    public func getTypeIcon(typeName: String): String {
        if (typeName == "personal_details") { return "👤" }
        if (typeName == "passport") { return "🛂" }
        if (typeName == "driver_license") { return "🚗" }
        if (typeName == "identity_card") { return "🪪" }
        if (typeName == "address") { return "📍" }
        if (typeName == "phone") { return "📱" }
        if (typeName == "email") { return "✉️" }
        return "📄"
    }

    private func typeNameToTLObject(typeName: String): Option<TLObject> {
        if (typeName == "personal_details") { return Some(SecureValueTypePersonalDetails()) }
        if (typeName == "passport") { return Some(SecureValueTypePassport()) }
        if (typeName == "driver_license") { return Some(SecureValueTypeDriverLicense()) }
        if (typeName == "identity_card") { return Some(SecureValueTypeIdentityCard()) }
        if (typeName == "address") { return Some(SecureValueTypeAddress()) }
        if (typeName == "phone") { return Some(SecureValueTypePhone()) }
        if (typeName == "email") { return Some(SecureValueTypeEmail()) }
        return None
    }
}
