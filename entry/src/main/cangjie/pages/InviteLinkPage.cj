package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import std.sync.*
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.models.InviteLinkData

/**
 * Phase S1: 邀请链接管理页面
 * 对应 TelegramHarmony InviteLinkPage.ets
 * 
 * 功能:
 * - 显示当前邀请链接列表（永久链接 + 临时链接）
 * - 创建新链接
 * - 撤销链接
 * - 复制链接 URL
 */
@Component
public class InviteLinkPage {
    @State var activeLinks: ArrayList<InviteLinkData> = ArrayList<InviteLinkData>()
    @State var revokedLinks: ArrayList<InviteLinkData> = ArrayList<InviteLinkData>()
    @State var isLoading: Bool = true
    @State var showRevokeConfirm: Bool = false
    @State var showCopiedToast: Bool = false
    @State var copiedLink: String = ""
    @State var revokeTargetLink: String = ""
    @State var groupName: String = ""

    protected override func aboutToAppear(): Unit {
        this.groupName = getSelectedChatName()
        this.loadInviteLinks()
    }

    private func loadInviteLinks(): Unit {
        this.isLoading = true
        let peerType = getSelectedChatPeerType()
        let peerId = getSelectedChatId()
        spawn {
            try {
                let msgService = getRealMessageService()
                // 获取活跃链接
                let active = msgService.getExportedChatInvites(peerType, peerId)
                // 获取已撤销链接
                let revoked = msgService.getExportedChatInvites(peerType, peerId, revoked: true)
                Hilog.info(0, "CjTelegram", "[InviteLinkPage] Loaded ${active.size} active, ${revoked.size} revoked links")
                launch {
                    this.activeLinks = active
                    this.revokedLinks = revoked
                    this.isLoading = false
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[InviteLinkPage] Load failed: ${e}")
                launch { this.isLoading = false }
            }
        }
    }

    private func createNewLink(): Unit {
        let peerType = getSelectedChatPeerType()
        let peerId = getSelectedChatId()
        spawn {
            try {
                let msgService = getRealMessageService()
                let newLink = msgService.exportChatInvite(peerType, peerId)
                if (newLink.size > 0) {
                    Hilog.info(0, "CjTelegram", "[InviteLinkPage] Created new link: ${newLink}")
                    // 重新加载列表
                    this.loadInviteLinks()
                } else {
                    Hilog.info(0, "CjTelegram", "[InviteLinkPage] Create link failed")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[InviteLinkPage] Create link error: ${e}")
            }
        }
    }

    private func revokeLink(link: String): Unit {
        let peerType = getSelectedChatPeerType()
        let peerId = getSelectedChatId()
        spawn {
            try {
                let msgService = getRealMessageService()
                let ok = msgService.revokeExportedChatInvite(peerType, peerId, link)
                if (ok) {
                    Hilog.info(0, "CjTelegram", "[InviteLinkPage] Revoked link: ${link}")
                    this.loadInviteLinks()
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[InviteLinkPage] Revoke error: ${e}")
            }
        }
        this.showRevokeConfirm = false
        this.revokeTargetLink = ""
    }

    private func copyLinkToClipboard(link: String): Unit {
        this.copiedLink = link
        this.showCopiedToast = true
        // Store globally so other parts of the app can access
        setClipboardText(link)
        Hilog.info(0, "CjTelegram", "[InviteLinkPage] Copied link: ${link}")
        let _ = spawn {
            sleep(Duration.second * 2)
            launch { this.showCopiedToast = false }
        }
    }

    private func formatDate(timestamp: Int32): String {
        if (timestamp == 0) { return "" }
        // 简单格式化：显示天数前
        return "date:${timestamp}"
    }

    private func getActiveLinkEntries(): Array<InviteLinkData> {
        return this.activeLinks.toArray()
    }

    private func getRevokedLinkEntries(): Array<InviteLinkData> {
        return this.revokedLinks.toArray()
    }

    public func build() {
        NavDestination() {
            Stack {
                Column {
                    if (this.isLoading) {
                        Column {
                            Text("Loading invite links...")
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
                                // === 永久链接 section ===
                                this.permanentLinkSection()

                                // === 创建新链接 ===
                                this.createNewLinkButton()

                                // === 临时链接 section ===
                                this.additionalLinksSection()

                                // === 已撤销链接 section ===
                                this.revokedLinksSection()
                            }
                            .width(100.percent)
                        }
                        .layoutWeight(1)
                    }
                }
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0xF2F2F7)

                // 复制成功 Toast
                if (this.showCopiedToast) {
                    Column {
                        Text("Link copied!")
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
                        this.showCopiedToast = false
                    })
                }

                // 撤销确认对话框
                if (this.showRevokeConfirm) {
                    this.revokeConfirmDialog()
                }
            }
        }
        .title("Invite Links")
    }

    // ==================== @Builder sections ====================

    private func hasPermanentLink(): Bool {
        return this.findPermanentLink().size > 0
    }

    @Builder private func permanentLinkSection(): Unit {
        // 查找永久链接
        if (this.hasPermanentLink()) {
            Text("PRIMARY LINK")
                .fontSize(13)
                .fontColor(0x8E8E93)
                .margin(left: 16, top: 16, bottom: 8)
                .width(100.percent)

            Column {
                Row {
                    // 链接图标
                    Row {
                        Text("🔗")
                            .fontSize(20)
                    }
                    .width(44)
                    .height(44)
                    .justifyContent(FlexAlign.Center)
                    .backgroundColor(0xE8F8ED)
                    .borderRadius(22)
                    .margin(right: 12)

                    // 链接信息
                    Column {
                        Text("Permanent Link")
                            .fontSize(17)
                            .fontColor(0x000000)
                        Text(this.findPermanentLink())
                            .fontSize(13)
                            .fontColor(0x0088CC)
                            .margin(top: 2)
                            .maxLines(1)
                            .textOverflow(TextOverflow.Ellipsis)
                        Text(this.getPermanentUsageText())
                            .fontSize(12)
                            .fontColor(0x8E8E93)
                            .margin(top: 4)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                }
                .width(100.percent)
                .padding(left: 16, right: 16, top: 12, bottom: 12)

                // 复制按钮
                Row {
                    Text("Copy Link")
                        .fontSize(14)
                        .fontColor(0x0088CC)
                        .padding(left: 24, right: 24, top: 8, bottom: 8)
                        .backgroundColor(0xE3F2FD)
                        .borderRadius(16)
                        .onClick({ evt =>
                            this.copyLinkToClipboard(this.findPermanentLink())
                        })
                }
                .width(100.percent)
                .padding(left: 16, right: 16, bottom: 12)
            }
            .backgroundColor(0xFFFFFF)
            .borderRadius(12)
            .margin(left: 16, right: 16)

            Text("Anyone can use this link to join your group.")
                .fontSize(13)
                .fontColor(0x8E8E93)
                .margin(left: 16, right: 16, top: 8)
        }
    }

    @Builder private func createNewLinkButton(): Unit {
        Column {
            Row {
                Row {
                    Text("+")
                        .fontSize(22)
                        .fontColor(0x0088CC)
                        .fontWeight(FontWeight.Bold)
                }
                .width(40)
                .height(40)
                .justifyContent(FlexAlign.Center)
                .backgroundColor(0xE3F2FD)
                .borderRadius(20)
                .margin(right: 12)

                Text("Create New Link")
                    .fontSize(17)
                    .fontColor(0x0088CC)
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)
            .onClick({ evt =>
                this.createNewLink()
            })
        }
        .backgroundColor(0xFFFFFF)
        .borderRadius(12)
        .margin(left: 16, right: 16, top: 24)
    }

    private func hasTemporaryLinks(): Bool {
        return this.getTemporaryLinks().size > 0
    }

    @Builder private func additionalLinksSection(): Unit {
        if (this.hasTemporaryLinks()) {
            Text("ADDITIONAL LINKS")
                .fontSize(13)
                .fontColor(0x8E8E93)
                .margin(left: 16, top: 24, bottom: 8)
                .width(100.percent)

            Column {
                ForEach(this.getTemporaryLinks(), { linkData: InviteLinkData, idx: Int64 =>
                    Column {
                        Row {
                            Row {
                                Text("🔗")
                                    .fontSize(18)
                            }
                            .width(40)
                            .height(40)
                            .justifyContent(FlexAlign.Center)
                            .backgroundColor(0xE3F2FD)
                            .borderRadius(20)
                            .margin(right: 12)

                            Column {
                                Text(this.getLinkTitle(linkData))
                                    .fontSize(16)
                                    .fontColor(0x000000)
                                Text(linkData.link)
                                    .fontSize(13)
                                    .fontColor(0x0088CC)
                                    .margin(top: 2)
                                    .maxLines(1)
                                    .textOverflow(TextOverflow.Ellipsis)
                                Text(this.getLinkInfoText(linkData))
                                    .fontSize(12)
                                    .fontColor(0x8E8E93)
                                    .margin(top: 4)
                            }
                            .alignItems(HorizontalAlign.Start)
                            .layoutWeight(1)
                        }
                        .width(100.percent)
                        .padding(left: 16, right: 16, top: 10, bottom: 6)

                        // 操作按钮
                        Row {
                            Text("Copy")
                                .fontSize(13)
                                .fontColor(0x0088CC)
                                .padding(left: 16, right: 16, top: 6, bottom: 6)
                                .backgroundColor(0xE3F2FD)
                                .borderRadius(14)
                                .onClick({ evt2 =>
                                    this.copyLinkToClipboard(linkData.link)
                                })
                            Text("Revoke")
                                .fontSize(13)
                                .fontColor(0xFF3B30)
                                .padding(left: 16, right: 16, top: 6, bottom: 6)
                                .backgroundColor(0xFFE6E6)
                                .borderRadius(14)
                                .margin(left: 8)
                                .onClick({ evt2 =>
                                    this.revokeTargetLink = linkData.link
                                    this.showRevokeConfirm = true
                                })
                        }
                        .width(100.percent)
                        .padding(left: 16, right: 16, bottom: 10)
                    }
                })
            }
            .backgroundColor(0xFFFFFF)
            .borderRadius(12)
            .margin(left: 16, right: 16)
        }
    }

    private func hasRevokedLinks(): Bool {
        return this.getRevokedLinkEntries().size > 0
    }

    @Builder private func revokedLinksSection(): Unit {
        if (this.hasRevokedLinks()) {
            Text("REVOKED LINKS")
                .fontSize(13)
                .fontColor(0x8E8E93)
                .margin(left: 16, top: 24, bottom: 8)
                .width(100.percent)

            Column {
                ForEach(this.getRevokedLinkEntries(), { linkData: InviteLinkData, idx: Int64 =>
                    Row {
                        Row {
                            Text("🔗")
                                .fontSize(18)
                        }
                        .width(40)
                        .height(40)
                        .justifyContent(FlexAlign.Center)
                        .backgroundColor(0xF2F2F7)
                        .borderRadius(20)
                        .margin(right: 12)

                        Column {
                            Text(this.getLinkTitle(linkData))
                                .fontSize(16)
                                .fontColor(0x8E8E93)
                            Text("Revoked")
                                .fontSize(13)
                                .fontColor(0xFF3B30)
                                .margin(top: 2)
                            Text(this.getLinkInfoText(linkData))
                                .fontSize(12)
                                .fontColor(0x8E8E93)
                                .margin(top: 4)
                        }
                        .alignItems(HorizontalAlign.Start)
                        .layoutWeight(1)
                    }
                    .width(100.percent)
                    .padding(left: 16, right: 16, top: 10, bottom: 10)
                    .opacity(0.6)
                })
            }
            .backgroundColor(0xFFFFFF)
            .borderRadius(12)
            .margin(left: 16, right: 16, bottom: 40)
        }
    }

    @Builder private func revokeConfirmDialog(): Unit {
        Column {
            Column {
                Text("Revoke Link")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .margin(bottom: 8)

                Text("Are you sure you want to revoke this link? People will no longer be able to join using it.")
                    .fontSize(14)
                    .fontColor(0x8E8E93)
                    .margin(bottom: 20)

                Row {
                    Text("Cancel")
                        .fontSize(17)
                        .fontColor(0x0088CC)
                        .layoutWeight(1)
                        .textAlign(TextAlign.Center)
                        .onClick({ evt =>
                            this.showRevokeConfirm = false
                            this.revokeTargetLink = ""
                        })

                    Text("Revoke")
                        .fontSize(17)
                        .fontColor(0xFF3B30)
                        .layoutWeight(1)
                        .textAlign(TextAlign.Center)
                        .onClick({ evt =>
                            this.revokeLink(this.revokeTargetLink)
                        })
                }
                .width(100.percent)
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
            this.showRevokeConfirm = false
            this.revokeTargetLink = ""
        })
    }

    // ==================== Helper functions ====================

    private func findPermanentLink(): String {
        for (link in this.activeLinks) {
            if (link.isPermanent) {
                return link.link
            }
        }
        return ""
    }

    private func getPermanentUsageText(): String {
        for (link in this.activeLinks) {
            if (link.isPermanent) {
                return "${link.usageCount} joined"
            }
        }
        return ""
    }

    private func getTemporaryLinks(): Array<InviteLinkData> {
        let temp = ArrayList<InviteLinkData>()
        for (link in this.activeLinks) {
            if (!link.isPermanent) {
                temp.add(link)
            }
        }
        return temp.toArray()
    }

    private func getLinkTitle(linkData: InviteLinkData): String {
        if (linkData.title.size > 0) {
            return linkData.title
        }
        if (linkData.isPermanent) {
            return "Permanent Link"
        }
        return "Invite Link"
    }

    private func getLinkInfoText(linkData: InviteLinkData): String {
        var info = "${linkData.usageCount} joined"
        if (linkData.usageLimit > 0) {
            info = info + " / limit: ${linkData.usageLimit}"
        }
        return info
    }
}
