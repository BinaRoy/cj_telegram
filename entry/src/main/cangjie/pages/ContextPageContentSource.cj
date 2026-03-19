package ohos_app_cangjie_entry.pages

import ohos_app_cangjie_entry.core.mtproto.PeerNearbyEntry

/**
 * 附近的人上下文菜单内容源 (PNEAR-UI-2)
 *
 * 对应 iOS ContextControllerContentSourceImpl
 * 用于群组/频道项长按时的上下文菜单
 * 鸿蒙侧简化：通过 onContextAction 回调传递，不实现独立 ContentSource
 */
public class ContextPageContentSource {
    public var peer: PeerNearbyEntry = PeerNearbyEntry()
    public var onMessage: () -> Unit = { => }
    public var onOpenChat: () -> Unit = { => }
    public var onOpenProfile: () -> Unit = { => }
}
