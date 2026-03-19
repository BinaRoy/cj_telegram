package ohos_app_cangjie_entry.pages

import ohos_app_cangjie_entry.core.mtproto.PeerNearbyEntry

/**
 * PeersNearbyPage 回调参数 (PNEAR-UI-1)
 *
 * 对应 iOS PeersNearbyControllerArguments
 * 持有页面所需的回调：toggleVisibility, openProfile, openChat, openCreateGroup
 */
public class PeersNearbyPageArguments {
    public var onToggleVisibility: (Bool) -> Unit = { _ => }
    public var onOpenProfile: (PeerNearbyEntry) -> Unit = { _ => }
    public var onOpenChat: (PeerNearbyEntry) -> Unit = { _ => }
    public var onOpenCreateGroup: (Float64, Float64, String) -> Unit = { _, _, _ => }
}
