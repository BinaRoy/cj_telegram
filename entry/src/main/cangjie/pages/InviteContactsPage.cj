package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import std.collection.HashMap
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.bindings.*

/**
 * 邀请联系人页面（Invite Friends）
 *
 * 对应 iOS ContactListUI InviteContactsController
 * 邀请系统通讯录联系人使用 Telegram
 *
 * 功能:
 * - 读取系统通讯录（ContactsHelperUtils，当前 stub 返回空）
 * - 多选联系人
 * - Select All / Deselect All
 * - Share Telegram 复制邀请链接
 *
 * DEFERRED: ContactsHelperBinding.enumerateContacts 为 stub，
 * 系统联系人列表为空，待 Contact Kit 绑定验证后替换。
 */
@Component
public class InviteContactsPage {
    @State var systemContacts: ArrayList<SystemContactData> = ArrayList<SystemContactData>()
    @State var selectedIds: ArrayList<String> = ArrayList<String>()
    @State var isLoading: Bool = false
    @State var hasPermission: Bool = false
    @State var permissionDenied: Bool = false
    @State var searchText: String = ""
    @State var showCopiedToast: Bool = false

    @Consume var pageStack: NavPathStack

    /**
     * 生成联系人稳定 ID（用于选择状态）
     */
    func contactId(c: SystemContactData): String {
        return c.phoneNumber + "_" + c.displayName
    }

    func isSelected(c: SystemContactData): Bool {
        let id = this.contactId(c)
        for (sid in this.selectedIds) {
            if (sid == id) { return true }
        }
        return false
    }

    func toggleSelection(c: SystemContactData) {
        let id = this.contactId(c)
        let newList = ArrayList<String>()
        var found = false
        for (sid in this.selectedIds) {
            if (sid == id) {
                found = true
            } else {
                newList.add(sid)
            }
        }
        if (!found) {
            newList.add(id)
        }
        this.selectedIds = newList
    }

    func selectAll() {
        let all = ArrayList<String>()
        for (c in this.systemContacts) {
            all.add(this.contactId(c))
        }
        this.selectedIds = all
    }

    func deselectAll() {
        this.selectedIds = ArrayList<String>()
    }

    func shareTelegram() {
        let link = getInviteLinkUrl()
        Hilog.info(0, "CjTelegram", "[InviteContactsPage] Share Telegram: ${link}")
        setClipboardText(link)
        this.showCopiedToast = true
        let _ = spawn {
            sleep(Duration.second * 2)
            launch { this.showCopiedToast = false }
        }
    }

    func loadContacts() {
        this.isLoading = true
        let utils = getContactsHelperUtils()
        if (!utils.checkContactsPermission()) {
            utils.requestContactsPermission({ granted: Bool =>
                    launch {
                        this.hasPermission = granted
                        this.permissionDenied = !granted
                        if (granted) {
                            spawn {
                                let list = utils.readSystemContacts()
                                launch {
                                    this.systemContacts = list
                                    this.isLoading = false
                                }
                            }
                        } else {
                            this.isLoading = false
                        }
                    }
            })
        } else {
            this.hasPermission = true
            spawn {
                let list = utils.readSystemContacts()
                launch {
                    this.systemContacts = list
                    this.isLoading = false
                }
            }
        }
    }

    protected override func aboutToAppear(): Unit {
        this.loadContacts()
    }

    @Builder
    func buildContactRow(c: SystemContactData) {
        ListItem {
            Row {
                Row {
                    if (this.isSelected(c)) {
                        Text("V")
                            .fontSize(14)
                            .fontColor(0xFFFFFF)
                    }
                }
                .width(24)
                .height(24)
                .borderRadius(12)
                .backgroundColor(if (this.isSelected(c)) { 0x317AFF } else { 0xE0E0E0 })
                .justifyContent(FlexAlign.Center)
                .alignItems(VerticalAlign.Center)
                .margin(right: 12)

                Column {
                    Text(c.displayName)
                        .fontSize(17)
                        .fontColor(0x000000)
                        .maxLines(1)
                        .textOverflow(TextOverflow.Ellipsis)
                    if (c.phoneNumber.size > 0) {
                        Text(c.phoneNumber)
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .margin(top: 2)
                            .maxLines(1)
                            .textOverflow(TextOverflow.Ellipsis)
                    }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)
            .onClick({ evt =>
                this.toggleSelection(c)
            })
        }
    }

    public func build() {
        NavDestination() {
            Column {
                Row {
                    Text("<")
                        .fontSize(17)
                        .fontColor(0x317AFF)
                        .onClick({ evt =>
                            this.pageStack.pop()
                        })

                    Blank()
                        .layoutWeight(1)

                    Text("Invite Friends")
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0x000000)

                    Blank()
                        .layoutWeight(1)

                    if (this.systemContacts.size > 0) {
                        Text(if (this.selectedIds.size >= this.systemContacts.size) { "Deselect All" } else { "Select All" })
                            .fontSize(17)
                            .fontColor(0x317AFF)
                            .onClick({ evt =>
                                if (this.selectedIds.size >= this.systemContacts.size) {
                                    this.deselectAll()
                                } else {
                                    this.selectAll()
                                }
                            })
                    } else {
                        Text("")
                            .fontSize(17)
                            .width(80)
                    }
                }
                .width(100.percent)
                .height(56)
                .padding(left: 16, right: 16)
                .backgroundColor(0xF7F7F7)
                .alignItems(VerticalAlign.Center)

                Divider()
                    .color(0xE5E5EA)
                    .strokeWidth(0.5)

                if (this.isLoading) {
                    Column {
                        LoadingProgress()
                            .width(32)
                            .height(32)
                            .color(0x317AFF)
                        Text("Loading contacts...")
                            .fontSize(14)
                            .fontColor(0x999999)
                            .margin(top: 8)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                } else if (this.permissionDenied) {
                    Column {
                        Text("Contacts permission required")
                            .fontSize(16)
                            .fontColor(0x000000)
                        Text("Grant permission to invite friends from your contacts")
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .margin(top: 8)
                            .textAlign(TextAlign.Center)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                } else if (this.systemContacts.isEmpty()) {
                    Column {
                        Text("No contacts")
                            .fontSize(16)
                            .fontColor(0x000000)
                        Text("Your contacts will appear here when available")
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .margin(top: 8)
                            .textAlign(TextAlign.Center)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                } else {
                    List {
                        ForEach(this.systemContacts, { c: SystemContactData, _idx: Int64 =>
                            this.buildContactRow(c)
                        })
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .divider(ListDividerOptions(strokeWidth: 0.5, color: 0xE5E5EA, startMargin: 52, endMargin: 0))
                }

                Row {
                    Button("Share Telegram")
                        .width(100.percent)
                        .height(48)
                        .fontSize(17)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(0xFFFFFF)
                        .backgroundColor(0x317AFF)
                        .borderRadius(24)
                        .onClick({ evt =>
                            this.shareTelegram()
                        })
                }
                .width(100.percent)
                .padding(left: 16, right: 16, top: 16, bottom: 24)
                .backgroundColor(0xFFFFFF)
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)

            if (this.showCopiedToast) {
                Column {
                    Text("Link copied to clipboard")
                        .fontSize(14)
                        .fontColor(0xFFFFFF)
                        .padding(left: 16, right: 16, top: 10, bottom: 10)
                        .backgroundColor(0x99000000)
                        .borderRadius(8)
                }
                .width(100.percent)
                .position(x: 0, y: 0)
                .margin(top: 100)
                .alignItems(HorizontalAlign.Center)
            }
        }
    }
}
