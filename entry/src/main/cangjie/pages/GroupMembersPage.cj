package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.components.ItemListPeerComponent

/**
 * Phase S4/S5: 群组成员页面（增强版）
 * 
 * 功能:
 * - 显示群组成员列表
 * - 搜索过滤
 * - 长按显示操作菜单（封禁/踢出）
 * - 封禁状态指示
 */
@Component
public class GroupMembersPage {
    @State var members: ArrayList<ContactDisplayData> = ArrayList<ContactDisplayData>()
    @State var isLoading: Bool = false
    @State var searchText: String = ""
    @State var activeFilter: String = "recent"  // recent, admins, bots, kicked
    @State var showActionMenu: Bool = false
    @State var selectedMemberId: Int64 = 0
    @State var selectedMemberName: String = ""
    @State var selectedMemberAccessHash: Int64 = 0
    @State var actionResult: String = ""
    @State var showResult: Bool = false
    
    protected override func aboutToAppear(): Unit {
        this.loadMembers()
    }
    
    func loadMembers() {
        this.isLoading = true
        let filterCopy = this.activeFilter
        spawn {
            try {
                let peerId = getSelectedChatId()
                let peerType = getSelectedChatPeerType()
                if (peerType == "channel" || peerType == "supergroup") {
                    let msgService = getRealMessageService()
                    let members = msgService.getChannelMembers(peerId, filterCopy)
                    Hilog.info(0, "CjTelegram", "[GroupMembersPage] Loaded ${members.size} channel members (filter=${filterCopy})")
                    launch {
                        this.members = members
                        this.isLoading = false
                    }
                } else {
                    let service = getRealContactService()
                    let contacts = service.getContacts()
                    Hilog.info(0, "CjTelegram", "[GroupMembersPage] Loaded ${contacts.size} contacts (basic group fallback)")
                    launch {
                        this.members = contacts
                        this.isLoading = false
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[GroupMembersPage] Load failed: ${e}")
                launch { this.isLoading = false }
            }
        }
    }

    private func showActionsForMember(member: ContactDisplayData): Unit {
        this.selectedMemberId = member.userId
        this.selectedMemberName = member.getDisplayName()
        this.selectedMemberAccessHash = member.accessHash
        this.showActionMenu = true
    }

    private func banSelectedMember(): Unit {
        this.showActionMenu = false
        let peerId = getSelectedChatId()
        let targetId = this.selectedMemberId
        let targetHash = this.selectedMemberAccessHash
        let targetName = this.selectedMemberName
        spawn {
            try {
                let msgService = getRealMessageService()
                // 禁止发送消息 (bit 1)
                let ok = msgService.banMember(peerId, targetId, targetHash, 2, 0)
                let result = if (ok) { "Banned ${targetName}" } else { "Failed to ban" }
                launch {
                    this.actionResult = result
                    this.showResult = true
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[GroupMembersPage] Ban failed: ${e}")
            }
        }
    }

    private func kickSelectedMember(): Unit {
        this.showActionMenu = false
        let peerId = getSelectedChatId()
        let targetId = this.selectedMemberId
        let targetHash = this.selectedMemberAccessHash
        let targetName = this.selectedMemberName
        let membersCopy = ArrayList<ContactDisplayData>()
        for (m in this.members) { membersCopy.add(m) }
        spawn {
            try {
                let msgService = getRealMessageService()
                let ok = msgService.kickMember(peerId, targetId, targetHash)
                if (ok) {
                    // 从列表中移除
                    let newList = ArrayList<ContactDisplayData>()
                    for (m in membersCopy) {
                        if (m.userId != targetId) {
                            newList.add(m)
                        }
                    }
                    launch {
                        this.actionResult = "Removed ${targetName}"
                        this.members = newList
                        this.showResult = true
                    }
                } else {
                    launch {
                        this.actionResult = "Failed to remove"
                        this.showResult = true
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[GroupMembersPage] Kick failed: ${e}")
            }
        }
    }

    private func promoteSelectedMember(): Unit {
        this.showActionMenu = false
        let peerId = getSelectedChatId()
        let targetId = this.selectedMemberId
        let targetHash = this.selectedMemberAccessHash
        let targetName = this.selectedMemberName
        spawn {
            try {
                let msgService = getRealMessageService()
                // 基本管理员权限: change_info(1) + delete(8) + ban(16) + invite(32) + pin(128) = 185
                let ok = msgService.editAdmin(peerId, targetId, targetHash, 185, "")
                let result = if (ok) { "Promoted ${targetName} to admin" } else { "Failed to promote" }
                launch {
                    this.actionResult = result
                    this.showResult = true
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[GroupMembersPage] Promote failed: ${e}")
            }
        }
    }

    private func switchFilter(filterKey: String): Unit {
        if (this.activeFilter == filterKey) { return }
        this.activeFilter = filterKey
        this.loadMembers()
    }

    private func getFilterColor(key: String): Int64 {
        if (this.activeFilter == key) { return 0xFFFFFF }
        return 0x333333
    }

    private func getFilterWeight(key: String): FontWeight {
        if (this.activeFilter == key) { return FontWeight.Bold }
        return FontWeight.Normal
    }

    private func getFilterBgColor(key: String): Int64 {
        if (this.activeFilter == key) { return 0x0088CC }
        return 0xF0F0F0
    }

    private func getFilteredMembers(): ArrayList<ContactDisplayData> {
        if (this.searchText.size == 0) { return this.members }
        let filtered = ArrayList<ContactDisplayData>()
        let query = this.searchText.toAsciiLower()
        for (m in this.members) {
            if (m.getDisplayName().toAsciiLower().contains(query)) {
                filtered.add(m)
            }
        }
        return filtered
    }

    private func memberToPeerDisplay(member: ContactDisplayData): PeerDisplayData {
        let pd = getItemListPeerService().contactToPeerDisplay(member)
        if (member.role.size > 0) {
            if (member.role == "creator") {
                pd.statusText = "Owner"
            } else if (member.role == "admin") {
                pd.statusText = "Admin"
            } else if (member.role == "bot") {
                pd.statusText = "Bot"
            } else if (member.username.size > 0) {
                pd.statusText = "@" + member.username
            }
        }
        return pd
    }
    
    public func build() {
        NavDestination() {
            Stack {
                Column {
                    // 搜索框
                    TextInput(placeholder: "Search members...")
                        .width(100.percent)
                        .height(36)
                        .margin(left: 16, right: 16, top: 8, bottom: 8)
                        .backgroundColor(0xF0F0F0)
                        .borderRadius(18)
                        .padding(left: 16, right: 16)
                        .onChange({ value: String => this.searchText = value })
                    
                    // 筛选标签
                    Row {
                        this.filterTab("Recent", "recent")
                        this.filterTab("Admins", "admins")
                        this.filterTab("Bots", "bots")
                        this.filterTab("Kicked", "kicked")
                    }
                    .width(100.percent)
                    .height(40)
                    .padding(left: 8, right: 8)
                    .justifyContent(FlexAlign.SpaceEvenly)

                    if (this.isLoading) {
                        Column {
                            Text("Loading members...")
                                .fontSize(14)
                                .fontColor(0x999999)
                        }
                        .width(100.percent)
                        .layoutWeight(1)
                        .justifyContent(FlexAlign.Center)
                        .alignItems(HorizontalAlign.Center)
                    } else {
                        List {
                            ForEach(this.getFilteredMembers(), { member: ContactDisplayData, _idx: Int64 =>
                                ListItem {
                                    Column {
                                        ItemListPeerComponent(
                                            peerData: this.memberToPeerDisplay(member),
                                            onClick: { =>
                                                this.showActionsForMember(member)
                                            },
                                            onLongPress: { =>
                                                this.showActionsForMember(member)
                                            }
                                        )
                                    }
                                }
                            })
                        }
                        .width(100.percent)
                        .layoutWeight(1)
                        .divider(ListDividerOptions(strokeWidth: 0.5, color: 0xE0E0E0, startMargin: 68, endMargin: 16))
                    }
                }
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0xFFFFFF)

                // 操作菜单
                if (this.showActionMenu) {
                    this.memberActionMenu()
                }

                // 操作结果提示
                if (this.showResult) {
                    Column {
                        Text(this.actionResult)
                            .fontSize(14)
                            .fontColor(0xFFFFFF)
                            .padding(left: 20, right: 20, top: 10, bottom: 10)
                            .backgroundColor(0x333333)
                            .borderRadius(20)
                    }
                    .width(100.percent)
                    .height(100.percent)
                    .justifyContent(FlexAlign.End)
                    .alignItems(HorizontalAlign.Center)
                    .padding(bottom: 100)
                    .onClick({ evt =>
                        this.showResult = false
                    })
                }
            }
        }
        .title("Members")
    }

    @Builder private func filterTab(label: String, filterKey: String): Unit {
        Text(label)
            .fontSize(14)
            .fontColor(this.getFilterColor(filterKey))
            .fontWeight(this.getFilterWeight(filterKey))
            .padding(left: 12, right: 12, top: 6, bottom: 6)
            .backgroundColor(this.getFilterBgColor(filterKey))
            .borderRadius(14)
            .onClick({ evt =>
                this.switchFilter(filterKey)
            })
    }

    @Builder private func memberActionMenu(): Unit {
        Column {
            Column {
                Text(this.selectedMemberName)
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .margin(bottom: 16)

                // 设为管理员
                Row {
                    Text("Promote to Admin")
                        .fontSize(16)
                        .fontColor(0x0088CC)
                }
                .width(100.percent)
                .height(48)
                .justifyContent(FlexAlign.Center)
                .onClick({ evt =>
                    this.promoteSelectedMember()
                })

                // 封禁按钮
                Row {
                    Text("Restrict (Mute)")
                        .fontSize(16)
                        .fontColor(0xFF9800)
                }
                .width(100.percent)
                .height(48)
                .justifyContent(FlexAlign.Center)
                .onClick({ evt =>
                    this.banSelectedMember()
                })

                // 踢出按钮
                Row {
                    Text("Remove from Group")
                        .fontSize(16)
                        .fontColor(0xFF3B30)
                }
                .width(100.percent)
                .height(48)
                .justifyContent(FlexAlign.Center)
                .onClick({ evt =>
                    this.kickSelectedMember()
                })

                // 取消按钮
                Row {
                    Text("Cancel")
                        .fontSize(16)
                        .fontColor(0x0088CC)
                }
                .width(100.percent)
                .height(48)
                .justifyContent(FlexAlign.Center)
                .onClick({ evt =>
                    this.showActionMenu = false
                })
            }
            .width(80.percent)
            .padding(20)
            .backgroundColor(0xFFFFFF)
            .borderRadius(14)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0x66000000)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .onClick({ evt =>
            this.showActionMenu = false
        })
    }
}
