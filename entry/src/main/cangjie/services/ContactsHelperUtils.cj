package ohos_app_cangjie_entry.services

import kit.AbilityKit.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos.business_exception.BusinessException
import ohos_app_cangjie_entry.bindings.*

/**
 * ContactsHelperUtils — 联系人助手工具接口
 *
 * 对应 Telegram-iOS ContactsHelper 上层调用封装。
 * 提供：
 * - 请求通讯录权限（READ_CONTACTS / WRITE_CONTACTS）
 * - 读取系统联系人
 * - 同步 Telegram 联系人到系统通讯录
 *
 * 复用 RealContactService 获取 Telegram 联系人，不创建新的联系人服务。
 * 置于 services 包以避免 utils 与 services 循环依赖。
 */

private var _contactsHelperUtilsInstance: Option<ContactsHelperUtils> = None

/**
 * 获取 ContactsHelperUtils 单例
 */
public func getContactsHelperUtils(): ContactsHelperUtils {
    match (_contactsHelperUtilsInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = ContactsHelperUtils()
            _contactsHelperUtilsInstance = Some(inst)
            return inst
    }
}

/**
 * 联系人助手工具类
 */
public class ContactsHelperUtils {

    private var _binding: ContactsHelperBinding = getContactsHelperBinding()

    /**
     * 请求通讯录权限（读 + 写）
     * @param onResult 授权结果回调: true=已授权, false=用户拒绝
     */
    public func requestContactsPermission(onResult: (Bool) -> Unit): Unit {
        match (getGlobalAbilityContext()) {
            case Some(context) =>
                Hilog.info(0, "CjTelegram", "[ContactsHelperUtils] Requesting contacts permissions...")
                let atManager = AbilityAccessCtrl.createAtManager()
                let permissions: Array<String> = [
                    "ohos.permission.READ_CONTACTS",
                    "ohos.permission.WRITE_CONTACTS"
                ]
                try {
                    atManager.requestPermissionsFromUser(
                        context,
                        permissions,
                        { errorCode: Option<BusinessException>, data: Option<PermissionRequestResult> =>
                            match (errorCode) {
                                case Some(e) =>
                                    Hilog.info(0, "CjTelegram", "[ContactsHelperUtils] requestPermission error: ${e.message}")
                                    onResult(false)
                                case _ =>
                                    match (data) {
                                        case Some(result) =>
                                            var readGranted = false
                                            var writeGranted = false
                                            for (i in 0..result.authResults.size) {
                                                if (result.authResults[i] == 0) {
                                                    if (result.permissions[i] == "ohos.permission.READ_CONTACTS") {
                                                        readGranted = true
                                                    }
                                                    if (result.permissions[i] == "ohos.permission.WRITE_CONTACTS") {
                                                        writeGranted = true
                                                    }
                                                }
                                            }
                                            let ok = readGranted && writeGranted
                                            Hilog.info(0, "CjTelegram", "[ContactsHelperUtils] Contacts permission: read=${readGranted}, write=${writeGranted}")
                                            onResult(ok)
                                        case _ =>
                                            Hilog.info(0, "CjTelegram", "[ContactsHelperUtils] requestPermission: no result")
                                            onResult(false)
                                    }
                            }
                        }
                    )
                } catch (e: BusinessException) {
                    Hilog.info(0, "CjTelegram", "[ContactsHelperUtils] requestPermission BusinessException: ${e.message}")
                    onResult(false)
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[ContactsHelperUtils] requestPermission Exception: ${e}")
                    onResult(false)
                }
            case _ =>
                Hilog.info(0, "CjTelegram", "[ContactsHelperUtils] No UIAbilityContext, cannot request permission")
                onResult(false)
        }
    }

    /**
     * 检查通讯录权限是否已授权（读 + 写）
     */
    public func checkContactsPermission(): Bool {
        return this._binding.checkReadPermission() && this._binding.checkWritePermission()
    }

    /**
     * 读取系统联系人
     * @return 系统通讯录中的联系人列表
     * 调用前应确保已授权 READ_CONTACTS 权限。
     */
    public func readSystemContacts(): ArrayList<SystemContactData> {
        return this._binding.readSystemContacts()
    }

    /**
     * 同步 Telegram 联系人到系统通讯录
     * 复用 RealContactService.getContacts() 获取 Telegram 联系人，
     * 逐个调用平台 addContact 添加到系统通讯录。
     *
     * @param onProgress 进度回调 (current: Int32, total: Int32)
     * @return true 表示全部同步成功，false 表示部分或全部失败
     */
    public func syncTelegramContactsToSystem(onProgress: (Int32, Int32) -> Unit): Bool {
        if (!this._binding.checkWritePermission()) {
            Hilog.info(0, "CjTelegram", "[ContactsHelperUtils] syncTelegramContactsToSystem: WRITE_CONTACTS not granted")
            return false
        }

        let contactService = getRealContactService()
        let telegramContacts = contactService.getContacts()
        let total = Int32(telegramContacts.size)
        if (total == 0) {
            Hilog.info(0, "CjTelegram", "[ContactsHelperUtils] syncTelegramContactsToSystem: no Telegram contacts")
            onProgress(0, 0)
            return true
        }

        var successCount: Int32 = 0
        var idx: Int32 = 0
        for (c in telegramContacts) {
            let firstName = c.firstName
            let lastName = c.lastName
            let phone = if (c.phone.size > 0) { c.phone } else { "" }
            if (phone.size > 0) {
                let ok = this._binding.addContact(firstName, lastName, phone)
                if (ok) {
                    successCount = successCount + 1
                }
            }
            idx = idx + 1
            onProgress(idx, total)
        }

        Hilog.info(0, "CjTelegram", "[ContactsHelperUtils] syncTelegramContactsToSystem: ${successCount}/${total} synced")
        return successCount == total
    }
}
