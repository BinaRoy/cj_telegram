package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList

/**
 * 联系人列表 API 服务（ContactListUI 专用）
 *
 * 封装联系人列表相关的 TL 方法调用：
 * - contacts.getContacts — 委托 RealContactService.getContacts()
 * - contacts.search — 委托 RealContactService.searchContacts()
 * - contacts.getTopPeers — DEFERRED（TL 层未实现）
 *
 * 复用 RealContactService，不创建新的联系人服务（anti_pattern）。
 * 调用链：ContactListPage → ContactListService → RealContactService → MTProtoClient.send()
 */
private var _contactListServiceInstance: Option<ContactListService> = None

public func getContactListService(): ContactListService {
    match (_contactListServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = ContactListService()
            _contactListServiceInstance = Some(inst)
            return inst
    }
}

public class ContactListService {

    /**
     * 获取联系人列表
     * 调用 contacts.getContacts (0x5dd69e12)
     * 委托 RealContactService.getContacts()
     */
    public func getContacts(): ArrayList<ContactDisplayData> {
        return getRealContactService().getContacts()
    }

    /**
     * 搜索联系人
     * 调用 contacts.search (0x11f812d8)
     * 委托 RealContactService.searchContacts()
     */
    public func searchContacts(query: String, limit!: Int32 = 20): ArrayList<ContactDisplayData> {
        return getRealContactService().searchContacts(query, limit: limit)
    }

    /**
     * 获取常用联系人（Top Peers）
     * DEFERRED: contacts.getTopPeers TL 方法未在 TLMethods.cj 中实现。
     * 当前返回空列表。
     * 替换条件：TLMethods 新增 ContactsGetTopPeers 后实现。
     */
    public func getTopPeers(): ArrayList<ContactDisplayData> {
        Hilog.info(0, "CjTelegram", "[ContactListService] getTopPeers: DEFERRED (TL method not implemented)")
        return ArrayList<ContactDisplayData>()
    }
}
