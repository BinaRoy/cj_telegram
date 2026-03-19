package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import std.collection.HashMap
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.components.SelectablePeerComponent

/**
 * 创建群组页面（Phase B）
 * 
 * 对应 TelegramHarmony CreateGroupPage.ets
 * 
 * 两阶段流程:
 * 1. 选择成员（从联系人列表中多选）
 * 2. 设置群组名称并创建
 */
@Component
public class CreateGroupPage {
    @State var stage: Int32 = 1  // 1=选择成员, 2=设置群组信息
    @State var contacts: ArrayList<ContactDisplayData> = ArrayList<ContactDisplayData>()
    @State var selectedUserIds: ArrayList<Int64> = ArrayList<Int64>()
    @State var groupName: String = ""
    @State var isLoading: Bool = false
    @State var searchText: String = ""
    
    protected override func aboutToAppear(): Unit {
        this.loadContacts()
    }
    
    func loadContacts() {
        this.isLoading = true
        spawn {
            try {
                let service = getRealContactService()
                let contactList = service.getContacts()
                launch {
                    this.contacts = contactList
                    this.isLoading = false
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[CreateGroupPage] Load contacts failed: ${e}")
                launch { this.isLoading = false }
            }
        }
    }
    
    func isSelected(userId: Int64): Bool {
        for (id in this.selectedUserIds) {
            if (id == userId) { return true }
        }
        return false
    }
    
    func toggleSelection(userId: Int64) {
        let newList = ArrayList<Int64>()
        var found = false
        for (id in this.selectedUserIds) {
            if (id == userId) {
                found = true
                // 不添加（即移除）
            } else {
                newList.add(id)
            }
        }
        if (!found) {
            newList.add(userId)
        }
        this.selectedUserIds = newList
    }
    
    func createGroup() {
        if (this.groupName.isEmpty() || this.selectedUserIds.isEmpty()) { return }
        this.isLoading = true
        let titleCopy = this.groupName
        let membersCopy = this.selectedUserIds
        spawn {
            try {
                let service = getRealContactService()
                let success = service.createGroup(titleCopy, membersCopy)
                if (success) {
                    Hilog.info(0, "CjTelegram", "[CreateGroupPage] Group created: ${titleCopy}")
                } else {
                    Hilog.info(0, "CjTelegram", "[CreateGroupPage] Group creation failed")
                }
                launch { this.isLoading = false }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[CreateGroupPage] Create error: ${e}")
                launch { this.isLoading = false }
            }
        }
    }
    
    public func build() {
        NavDestination() {
            Column {
                if (this.stage == 1) {
                    // ==================== Stage 1: 选择成员 ====================
                    
                    // 已选成员预览
                    if (!this.selectedUserIds.isEmpty()) {
                        Row {
                            Text("${this.selectedUserIds.size} selected")
                                .fontSize(14)
                                .fontColor(0x317AFF)
                                .fontWeight(FontWeight.Medium)
                        }
                        .width(100.percent)
                        .height(36)
                        .padding(left: 16, right: 16)
                        .backgroundColor(0xF0F8FF)
                        .alignItems(VerticalAlign.Center)
                    }
                    
                    // 搜索框
                    TextInput(placeholder: "Search contacts...")
                        .width(100.percent)
                        .height(36)
                        .margin(left: 16, right: 16, top: 8, bottom: 8)
                        .backgroundColor(0xF0F0F0)
                        .borderRadius(18)
                        .padding(left: 16, right: 16)
                        .onChange({ value: String =>
                            this.searchText = value
                        })
                    
                    // 联系人列表（使用 SelectablePeerComponent）
                    List {
                        ForEach(this.contacts, { contact: ContactDisplayData, _idx: Int64 =>
                            ListItem {
                                Column {
                                    SelectablePeerComponent(
                                        peerId: contact.userId,
                                        displayName: contact.getDisplayName(),
                                        avatarUrl: getUserPhotoService().getUserPhotoPath(contact.userId),
                                        avatarColor: Int64(getAvatarColorForPeer(contact.userId)),
                                        isOnline: contact.isOnline,
                                        isSelected: this.isSelected(contact.userId),
                                        compact: true,
                                        onToggleSelection: { id: Int64 =>
                                            this.toggleSelection(id)
                                        }
                                    )
                                }
                            }
                        })
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .divider(ListDividerOptions(strokeWidth: 0.5, color: 0xE0E0E0, startMargin: 92, endMargin: 16))
                    
                    // 下一步按钮
                    Button("Next")
                        .width(100.percent)
                        .height(48)
                        .margin(left: 16, right: 16, bottom: 16)
                        .fontSize(16)
                        .fontColor(0xFFFFFF)
                        .backgroundColor(if (this.selectedUserIds.isEmpty()) { 0xCCCCCC } else { 0x317AFF })
                        .borderRadius(24)
                        .enabled(!this.selectedUserIds.isEmpty())
                        .onClick({ evt =>
                            this.stage = 2
                        })
                    
                } else {
                    // ==================== Stage 2: 设置群组信息 ====================
                    
                    Column {
                        TextInput(placeholder: "Group name")
                            .width(100.percent)
                            .height(48)
                            .margin(top: 16, bottom: 16)
                            .backgroundColor(0xF5F5F5)
                            .borderRadius(8)
                            .padding(left: 16, right: 16)
                            .fontSize(16)
                            .onChange({ value: String =>
                                this.groupName = value
                            })
                        
                        Text("${this.selectedUserIds.size} members")
                            .fontSize(14)
                            .fontColor(0x666666)
                            .margin(bottom: 16)
                        
                        Button(if (this.isLoading) { "Creating..." } else { "Create Group" })
                            .width(100.percent)
                            .height(48)
                            .fontSize(16)
                            .fontColor(0xFFFFFF)
                            .backgroundColor(if (this.groupName.isEmpty() || this.isLoading) { 0xCCCCCC } else { 0x317AFF })
                            .borderRadius(24)
                            .enabled(!this.groupName.isEmpty() && !this.isLoading)
                            .onClick({ evt =>
                                this.createGroup()
                            })
                    }
                    .width(100.percent)
                    .padding(left: 16, right: 16)
                }
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)
        }
        .title(if (this.stage == 1) { "Select Members" } else { "New Group" })
    }
}
