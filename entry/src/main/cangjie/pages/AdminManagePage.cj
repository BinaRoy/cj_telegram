package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.models.AdminMemberData

/**
 * Phase S3 + P6-5: 管理员管理页面
 * 
 * 功能:
 * - 显示当前管理员列表
 * - 每个管理员显示权限详情
 * - Owner 不可编辑
 * - 非 Owner 管理员可编辑权限（Toggle 切换 + Save）
 * - 保存后调用 channels.editAdmin (0xd33c8902)
 */
@Component
public class AdminManagePage {
    @State var admins: ArrayList<AdminMemberData> = ArrayList<AdminMemberData>()
    @State var isLoading: Bool = true
    @State var selectedAdmin: Int64 = 0
    @State var isSaving: Bool = false
    @State var saveResult: String = ""
    
    // Phase P6-5: 当前编辑中的权限 flags（从展开的 admin 复制，修改后保存回去）
    @State var editingFlags: Int32 = 0
    @State var editingRank: String = ""

    protected override func aboutToAppear(): Unit {
        this.loadAdmins()
    }

    private func loadAdmins(): Unit {
        this.isLoading = true
        let peerId = getSelectedChatId()
        spawn {
            try {
                let msgService = getRealMessageService()
                let adminList = msgService.getChannelAdmins(peerId)
                Hilog.info(0, "CjTelegram", "[AdminManagePage] Loaded admins")
                launch {
                    this.admins = adminList
                    this.isLoading = false
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[AdminManagePage] Load failed: ${e}")
                launch { this.isLoading = false }
            }
        }
    }

    private func getAdminEntries(): Array<AdminMemberData> {
        return this.admins.toArray()
    }

    private func isExpanded(userId: Int64): Bool {
        return this.selectedAdmin == userId
    }

    private func toggleExpand(userId: Int64, admin: AdminMemberData): Unit {
        if (this.selectedAdmin == userId) {
            this.selectedAdmin = 0
        } else {
            this.selectedAdmin = userId
            this.editingFlags = admin.adminFlags
            this.editingRank = admin.rank
            this.saveResult = ""
        }
    }

    // Phase P6-5: 切换权限位
    private func togglePermissionBit(bit: Int32): Unit {
        if ((this.editingFlags & bit) != 0) {
            // 清除位：使用 XOR
            this.editingFlags = this.editingFlags ^ bit
        } else {
            this.editingFlags = this.editingFlags | bit
        }
    }

    private func hasEditingPermission(bit: Int32): Bool {
        return (this.editingFlags & bit) != 0
    }

    // Phase P6-5: 保存权限变更
    private func saveAdminRights(admin: AdminMemberData): Unit {
        this.isSaving = true
        this.saveResult = ""
        let peerId = getSelectedChatId()
        let userId = admin.userId
        let accessHash = admin.userAccessHash
        let flags = this.editingFlags
        let rank = this.editingRank
        
        spawn {
            try {
                let msgService = getRealMessageService()
                let success = msgService.editAdmin(peerId, userId, accessHash, flags, rank)
                if (success) {
                    // 更新本地数据
                    admin.adminFlags = flags
                    admin.rank = rank
                    Hilog.info(0, "CjTelegram", "[AdminManagePage] P6-5: Admin rights saved")
                    // 刷新列表
                    let updatedList = ArrayList<AdminMemberData>()
                    for (a in this.admins) { updatedList.add(a) }
                    launch {
                        this.saveResult = "Saved"
                        this.admins = updatedList
                        this.isSaving = false
                    }
                } else {
                    Hilog.info(0, "CjTelegram", "[AdminManagePage] P6-5: Save failed")
                    launch {
                        this.saveResult = "Failed"
                        this.isSaving = false
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[AdminManagePage] P6-5: Save error: ${e}")
                launch {
                    this.saveResult = "Error"
                    this.isSaving = false
                }
            }
        }
    }

    public func build() {
        NavDestination() {
            Column {
                if (this.isLoading) {
                    Column {
                        Text("Loading admins...")
                            .fontSize(15)
                            .fontColor(0x8E8E93)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                } else {
                    Scroll {
                        Column {
                            Text("ADMINISTRATORS")
                                .fontSize(13)
                                .fontColor(0x8E8E93)
                                .margin(left: 16, top: 16, bottom: 8)
                                .width(100.percent)

                            Column {
                                ForEach(this.getAdminEntries(), { admin: AdminMemberData, idx: Int64 =>
                                    Column {
                                        Row {
                                            // 头像
                                            Row {
                                                Text(this.getAdminInitial(admin))
                                                    .fontSize(16)
                                                    .fontWeight(FontWeight.Bold)
                                                    .fontColor(0xFFFFFF)
                                            }
                                            .width(40)
                                            .height(40)
                                            .borderRadius(20)
                                            .backgroundColor(this.getAdminColor(admin))
                                            .justifyContent(FlexAlign.Center)
                                            .margin(right: 12)

                                            Column {
                                                Text(admin.getDisplayName())
                                                    .fontSize(16)
                                                    .fontColor(0x000000)
                                                Text(admin.getRoleLabel())
                                                    .fontSize(13)
                                                    .fontColor(this.getRoleLabelColor(admin))
                                                    .margin(top: 2)
                                            }
                                            .alignItems(HorizontalAlign.Start)
                                            .layoutWeight(1)

                                            Text(this.getChevron(admin.userId))
                                                .fontSize(14)
                                                .fontColor(0xCCCCCC)
                                        }
                                        .width(100.percent)
                                        .padding(left: 16, right: 16, top: 12, bottom: 12)
                                        .onClick({ evt =>
                                            this.toggleExpand(admin.userId, admin)
                                        })

                                        // Phase P6-5: 权限编辑区域（展开时显示）
                                        if (this.isExpanded(admin.userId)) {
                                            Column {
                                                if (admin.isCreator) {
                                                    // Owner: 显示所有权限为固定启用
                                                    Text("Owner has all permissions")
                                                        .fontSize(13)
                                                        .fontColor(0x8E8E93)
                                                        .margin(top: 4, bottom: 8)
                                                } else {
                                                    // 可编辑权限列表
                                                    this.editablePermRow("Change Info", 1)
                                                    this.editablePermRow("Post Messages", 2)
                                                    this.editablePermRow("Edit Messages", 4)
                                                    this.editablePermRow("Delete Messages", 8)
                                                    this.editablePermRow("Ban Users", 16)
                                                    this.editablePermRow("Invite Users", 32)
                                                    this.editablePermRow("Pin Messages", 128)
                                                    this.editablePermRow("Add Admins", 512)
                                                    this.editablePermRow("Manage Calls", 2048)
                                                    this.editablePermRow("Manage Topics", 8192)
                                                    
                                                    // 管理员头衔输入
                                                    Row {
                                                        Text("Title")
                                                            .fontSize(14)
                                                            .fontColor(0x333333)
                                                            .margin(right: 12)
                                                        TextInput(text: this.editingRank, placeholder: "Custom title...")
                                                            .layoutWeight(1)
                                                            .fontSize(14)
                                                            .onChange({ value: String =>
                                                                this.editingRank = value
                                                            })
                                                    }
                                                    .width(100.percent)
                                                    .height(44)
                                                    .alignItems(VerticalAlign.Center)
                                                    .padding(top: 4)
                                                    
                                                    // 保存按钮
                                                    Row {
                                                        Button(if (this.isSaving) { "Saving..." } else { "Save Changes" })
                                                            .fontSize(15)
                                                            .fontColor(0xFFFFFF)
                                                            .backgroundColor(if (this.isSaving) { 0xB0B0B0 } else { 0x317AFF })
                                                            .borderRadius(8)
                                                            .height(40)
                                                            .width(100.percent)
                                                            .enabled(!this.isSaving)
                                                            .onClick({ evt =>
                                                                this.saveAdminRights(admin)
                                                            })
                                                    }
                                                    .width(100.percent)
                                                    .padding(top: 12)
                                                    
                                                    // 保存结果
                                                    if (this.saveResult.size > 0) {
                                                        Text(this.saveResult)
                                                            .fontSize(13)
                                                            .fontColor(if (this.saveResult == "Saved") { 0x34C759 } else { 0xFF3B30 })
                                                            .margin(top: 4)
                                                    }
                                                }
                                            }
                                            .width(100.percent)
                                            .padding(left: 52, right: 16, top: 4, bottom: 12)
                                            .backgroundColor(0xF8F8F8)
                                        }
                                    }
                                })
                            }
                            .backgroundColor(0xFFFFFF)
                            .borderRadius(12)
                            .margin(left: 16, right: 16)

                            Text("Admins can manage messages, members, and group settings based on their permissions.")
                                .fontSize(13)
                                .fontColor(0x8E8E93)
                                .margin(left: 16, right: 16, top: 8, bottom: 40)
                        }
                        .width(100.percent)
                    }
                    .layoutWeight(1)
                }
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xF2F2F7)
        }
        .title("Administrators")
    }

    // Phase P6-5: 可编辑权限行（Toggle 开关）
    @Builder private func editablePermRow(label: String, bit: Int32): Unit {
        Row {
            Text(label)
                .fontSize(14)
                .fontColor(0x333333)
                .layoutWeight(1)
            Toggle(ToggleType.Switch, isOn: this.hasEditingPermission(bit))
                .width(48)
                .height(28)
                .onChange({ isOn: Bool =>
                    this.togglePermissionBit(bit)
                })
        }
        .width(100.percent)
        .height(40)
        .alignItems(VerticalAlign.Center)
    }

    // ==================== Helper functions ====================

    private func getAdminInitial(admin: AdminMemberData): String {
        if (admin.firstName.size > 0) {
            return admin.firstName.toRuneArray()[0].toString()
        }
        return "?"
    }

    private func getAdminColor(admin: AdminMemberData): Int64 {
        if (admin.isCreator) { return 0xFF9800 }
        return 0x317AFF
    }

    private func getRoleLabelColor(admin: AdminMemberData): Int64 {
        if (admin.isCreator) { return 0xFF9800 }
        return 0x0088CC
    }

    private func getChevron(userId: Int64): String {
        if (this.selectedAdmin == userId) { return "▼" }
        return "▶"
    }
}
