package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.models.Chat

/**
 * 最近联系人搜索节点数据层
 *
 * 对应 iOS ChatListSearchRecentPeersNode
 * 提供搜索界面顶部显示的最近联系人列表数据
 *
 * 调用链: Service → RealChatListService.getDialogs (获取最近对话)
 *
 * iOS 覆盖: getRecentPeers ✓ | peer filter by type DEFERRED(平台差异)
 */
private var _chatListSearchRecentPeersServiceInstance: Option<ChatListSearchRecentPeersService> = None

public func getChatListSearchRecentPeersService(): ChatListSearchRecentPeersService {
    match (_chatListSearchRecentPeersServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = ChatListSearchRecentPeersService()
            _chatListSearchRecentPeersServiceInstance = Some(inst)
            return inst
    }
}

public class ChatListSearchRecentPeersService {

    /**
     * 获取最近联系人列表
     * 从 RealChatListService 获取主列表前 N 个对话作为最近联系人
     *
     * @param limit 最多返回数量，默认 10
     * @return 最近联系人 Chat 列表（按最近对话时间排序）
     */
    public func getRecentPeers(limit!: Int32 = 10): ArrayList<Chat> {
        let chatListService = getRealChatListService()
        let dialogs = chatListService.getDialogs(limit: limit, offsetDate: 0, folderId: 0)
        Hilog.info(0, "CjTelegram", "%{public}s", ["[ChatListSearchRecentPeersService] getRecentPeers: " + dialogs.size.toString() + " peers"])
        return dialogs
    }
}
