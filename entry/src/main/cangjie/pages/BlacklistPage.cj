package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.core.mtproto.*

/**
 * Blacklist Page (Phase P4-3)
 * 
 * 真实屏蔽用户列表：
 * 1. aboutToAppear 时调用 contacts.getBlocked API 获取真实数据
 * 2. 每项显示头像 + 姓名 + 屏蔽时间
 * 3. 每项有「解除屏蔽」按钮，调用 contacts.unblock API
 * 4. 空列表时显示「暂无屏蔽用户」
 * 5. 加载失败显示重试按钮
 */
@Component
public class BlacklistPage {
    @Consume var pageStack: NavPathStack

    @State var blockedEntries: ArrayList<BlockedUserEntry> = ArrayList<BlockedUserEntry>()
    @State var isLoading: Bool = false
    @State var loadError: String = ""

    protected override func aboutToAppear(): Unit {
        this.loadBlockedUsers()
    }

    private func loadBlockedUsers() {
        this.isLoading = true
        this.loadError = ""
        spawn {
            try {
                let service = getRealContactService()
                let users = service.getBlockedUsers()
                let entries = ArrayList<BlockedUserEntry>()
                for (u in users) {
                    entries.add(BlockedUserEntry(u))
                }
                Hilog.info(0, "CjTelegram", "[BlacklistPage] Loaded ${entries.size} blocked users")
                launch {
                    this.blockedEntries = entries
                    this.isLoading = false
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[BlacklistPage] Load error: ${e}")
                launch {
                    this.isLoading = false
                    this.loadError = "Failed to load blocked users"
                }
            }
        }
    }

    private func unblockUserAt(idx: Int64) {
        if (idx < 0 || idx >= this.blockedEntries.size) { return }
        let entry = this.blockedEntries[idx]
        let userId = entry.data.userId
        let accessHash = entry.data.accessHash
        let displayName = entry.data.getDisplayName()
        let currentList = ArrayList<BlockedUserEntry>()
        for (e in this.blockedEntries) { currentList.add(e) }

        spawn {
            try {
                let service = getRealContactService()
                let success = service.unblockUser(userId, accessHash)
                if (success) {
                    // Remove from list
                    let newList = ArrayList<BlockedUserEntry>()
                    var i: Int64 = 0
                    while (i < currentList.size) {
                        if (i != idx) {
                            newList.add(currentList[i])
                        }
                        i = i + 1
                    }
                    Hilog.info(0, "CjTelegram", "[BlacklistPage] Unblocked ${displayName}")
                    launch { this.blockedEntries = newList }
                } else {
                    Hilog.info(0, "CjTelegram", "[BlacklistPage] Failed to unblock ${displayName}")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[BlacklistPage] Unblock error: ${e}")
            }
        }
    }

    public func build() {
        NavDestination() {
            Column {
                // Header
                Row {
                    Text("←")
                        .fontSize(20)
                        .fontColor(0x007AFF)
                        .onClick({ evt => this.pageStack.pop() })
                    Blank().layoutWeight(1)
                    Text("Blocked Users")
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0x000000)
                    Blank().layoutWeight(1)
                    Row { }.width(40)
                }
                .width(100.percent)
                .height(56)
                .padding(left: 16, right: 16)
                .backgroundColor(0xFFFFFF)
                .alignItems(VerticalAlign.Center)

                // Content area
                if (this.isLoading) {
                    // Loading state
                    Column {
                        LoadingProgress()
                            .width(32)
                            .height(32)
                            .color(0x007AFF)
                        Text("Loading...")
                            .fontSize(14)
                            .fontColor(0x999999)
                            .margin(top: 8)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .backgroundColor(0xF2F2F7)
                } else if (this.loadError.size > 0) {
                    // Error state with retry
                    Column {
                        Text(this.loadError)
                            .fontSize(15)
                            .fontColor(0xFF3B30)
                            .margin(bottom: 16)
                        Button("Retry")
                            .fontSize(16)
                            .fontColor(0xFFFFFF)
                            .backgroundColor(0x007AFF)
                            .width(120)
                            .height(40)
                            .borderRadius(20)
                            .onClick({ evt => this.loadBlockedUsers() })
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .backgroundColor(0xF2F2F7)
                } else if (this.blockedEntries.size == 0) {
                    // Empty state
                    Column {
                        Text("🚫")
                            .fontSize(48)
                            .margin(bottom: 12)
                        Text("No blocked users")
                            .fontSize(17)
                            .fontColor(0x8E8E93)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .backgroundColor(0xF2F2F7)
                } else {
                    // Blocked users list
                    List {
                        ForEach(this.blockedEntries, { entry: BlockedUserEntry, idx: Int64 =>
                            ListItem {
                                Row {
                                    // Avatar circle
                                    Column {
                                        Text(entry.data.getInitial())
                                            .fontSize(18)
                                            .fontColor(0xFFFFFF)
                                            .fontWeight(FontWeight.Medium)
                                    }
                                    .width(44)
                                    .height(44)
                                    .borderRadius(22)
                                    .backgroundColor(getAvatarColor(entry.data.userId))
                                    .justifyContent(FlexAlign.Center)
                                    .alignItems(HorizontalAlign.Center)

                                    // Name + date
                                    Column {
                                        Text(entry.data.getDisplayName())
                                            .fontSize(17)
                                            .fontColor(0x000000)
                                            .maxLines(1)
                                        Text(entry.data.getBlockedDateText())
                                            .fontSize(13)
                                            .fontColor(0x8E8E93)
                                            .margin(top: 2)
                                    }
                                    .layoutWeight(1)
                                    .alignItems(HorizontalAlign.Start)
                                    .margin(left: 12)

                                    // Unblock button
                                    Button("Unblock")
                                        .fontSize(14)
                                        .fontColor(0xFF3B30)
                                        .backgroundColor(0x00000000)
                                        .borderWidth(1)
                                        .borderColor(0xFF3B30)
                                        .borderRadius(14)
                                        .height(28)
                                        .onClick({ evt =>
                                            this.unblockUserAt(idx)
                                        })
                                }
                                .width(100.percent)
                                .height(64)
                                .padding(left: 16, right: 16)
                                .alignItems(VerticalAlign.Center)
                            }
                        })
                    }
                    .layoutWeight(1)
                    .divider(ListDividerOptions(strokeWidth: 1, color: 0xE5E5EA, startMargin: 72, endMargin: 0))
                    .backgroundColor(0xFFFFFF)
                }
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xF2F2F7)
        }
        .hideTitleBar(true)
    }
}

