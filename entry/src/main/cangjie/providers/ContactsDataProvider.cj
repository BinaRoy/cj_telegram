package ohos_app_cangjie_entry.providers

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.{getContactsService, setContactsNeedRefresh, checkAndClearContactsRefresh, ContactDisplayData, BlockedUserDisplayData}
import ohos_app_cangjie_entry.core.mtproto.InputPhoneContact
import std.collection.ArrayList

/**
 * ContactsDataProvider — 将 Contacts API 数据转为 UI 可用的 ViewModel
 *
 * 对应 iOS TelegramEngine.Contacts + TelegramEngineContacts 的 UI 适配层
 * 对应 telegram_engine_contacts feature TECNT-IF-1
 *
 * 职责：
 * - 联系人导入状态（lastImportedCount, lastError 等）
 * - 联系人同步进度/刷新标记（checkAndClearSyncNeeded）
 * - 联系人变更通知机制（notifyContactChanged）
 * - 委托 ContactsService 执行 TL 调用
 */
public class ContactsDataProvider {
    private let contactsService = getContactsService()
    private var lastImportStatus: ContactsImportStatus = ContactsImportStatus()

    /**
     * 批量导入联系人，并更新导入状态
     * @param contacts 待导入的联系人列表
     * @return 成功导入的联系人列表
     */
    public func importContacts(contacts: ArrayList<InputPhoneContact>): ArrayList<ContactDisplayData> {
        this.lastImportStatus = ContactsImportStatus()
        this.lastImportStatus.lastSuccess = false
        this.lastImportStatus.lastError = ""
        try {
            let result = this.contactsService.importContacts(contacts)
            this.lastImportStatus.lastSuccess = true
            this.lastImportStatus.lastImportedCount = Int32(result.size)
            Hilog.info(0, "CjTelegram", "[ContactsDataProvider] importContacts: ${result.size} imported")
            return result
        } catch (e: Exception) {
            this.lastImportStatus.lastError = e.toString()
            Hilog.info(0, "CjTelegram", "[ContactsDataProvider] importContacts failed: ${e}")
            return ArrayList<ContactDisplayData>()
        }
    }

    /**
     * 获取上次导入的状态（供 UI 显示）
     */
    public func getImportStatus(): ContactsImportStatus {
        return this.lastImportStatus
    }

    /**
     * 检查并清除同步刷新标记
     * 包装 RealContactService.checkAndClearContactsRefresh()
     * ContactListPage 轮询调用，检测到 true 时重新加载联系人
     */
    public func checkAndClearSyncNeeded(): Bool {
        return checkAndClearContactsRefresh()
    }

    /**
     * 通知联系人已变更，触发 ContactListPage 刷新
     * 包装 setContactsNeedRefresh()
     * 添加/删除/导入联系人后调用
     */
    public func notifyContactChanged(): Unit {
        setContactsNeedRefresh()
    }

    /**
     * 获取联系人列表（委托 ContactsService）
     */
    public func getContacts(): ArrayList<ContactDisplayData> {
        return this.contactsService.getContacts()
    }

    /**
     * 删除联系人（委托 ContactsService，成功后自动 notifyContactChanged）
     */
    public func deleteContacts(userIds: ArrayList<Int64>): Bool {
        let ok = this.contactsService.deleteContacts(userIds)
        if (ok) {
            this.notifyContactChanged()
        }
        return ok
    }

    /**
     * 添加联系人（委托 ContactsService，成功后自动 notifyContactChanged）
     */
    public func addContact(userId: Int64, accessHash: Int64, firstName: String, lastName: String, phone: String): Bool {
        let ok = this.contactsService.addContact(userId, accessHash, firstName, lastName, phone)
        if (ok) {
            this.notifyContactChanged()
        }
        return ok
    }

    /**
     * 获取屏蔽用户列表（委托 ContactsService）
     * 供 BlacklistPage 等 UI 使用
     */
    public func getBlockedUsers(): ArrayList<BlockedUserDisplayData> {
        return this.contactsService.getBlockedUsers()
    }

    /**
     * 屏蔽用户（委托 ContactsService，成功后自动 notifyContactChanged）
     */
    public func blockUser(userId: Int64, accessHash: Int64): Bool {
        let ok = this.contactsService.blockUser(userId, accessHash)
        if (ok) {
            this.notifyContactChanged()
        }
        return ok
    }

    /**
     * 解除屏蔽（委托 ContactsService，成功后自动 notifyContactChanged）
     */
    public func unblockUser(userId: Int64, accessHash: Int64): Bool {
        let ok = this.contactsService.unblockUser(userId, accessHash)
        if (ok) {
            this.notifyContactChanged()
        }
        return ok
    }
}

/**
 * 联系人导入状态（UI 可用的 ViewModel）
 */
public class ContactsImportStatus {
    public var lastSuccess: Bool = false
    public var lastImportedCount: Int32 = 0
    public var lastError: String = ""
}
