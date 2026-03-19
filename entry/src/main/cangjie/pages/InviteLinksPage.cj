package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.models.InviteLinkData

/**
 * 邀请链接主页面（Invite Links Page）
 *
 * 展示群组/频道的邀请链接列表（永久链接 + 附加链接），
 * 支持创建/编辑/删除/复制链接。
 *
 * 使用 InviteLinksService 封装 TL 方法。
 * 参考：InviteLinkViewController, FolderInviteLinkListController
 */
@Component
public class InviteLinksPage {
    @State var activeLinks: ArrayList<InviteLinkData> = ArrayList<InviteLinkData>()
    @State var revokedLinks: ArrayList<InviteLinkData> = ArrayList<InviteLinkData>()
    @State var isLoading: Bool = true
    @State var showRevokeConfirm: Bool = false
    @State var showDeleteConfirm: Bool = false
    @State var showCopiedToast: Bool = false
    @State var revokeTargetLink: String = ""
    @State var deleteTargetLink: String = ""
    @State var groupName: String = ""

    @Consume var pageStack: NavPathStack = NavPathStack()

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
                let svc = getInviteLinksService()
                let active = svc.getExportedChatInvites(peerType, peerId)
                let revoked = svc.getExportedChatInvites(peerType, peerId, revoked: true)
                launch {
                    this.activeLinks = active
                    this.revokedLinks = revoked
                    this.isLoading = false
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[InviteLinksPage] Load failed")
                launch { this.isLoading = false }
            }
        }
    }

    private func createNewLink(): Unit {
        setPendingInviteLinkEdit("")
        this.pageStack.pushPathByName("InviteLinkEditPage", "")
    }

    private func editLink(linkData: InviteLinkData): Unit {
        setPendingInviteLinkEdit(linkData.link)
        this.pageStack.pushPathByName("InviteLinkEditPage", "")
    }

    private func revokeLink(link: String): Unit {
        let peerType = getSelectedChatPeerType()
        let peerId = getSelectedChatId()
        spawn {
            try {
                let ok = getInviteLinksService().editExportedChatInvite(peerType, peerId, link, revoked: true)
                if (ok) {
                    launch { this.loadInviteLinks() }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[InviteLinksPage] Revoke error")
            }
        }
        this.showRevokeConfirm = false
        this.revokeTargetLink = ""
    }

    private func deleteLink(link: String): Unit {
        let peerType = getSelectedChatPeerType()
        let peerId = getSelectedChatId()
        spawn {
            try {
                let ok = getInviteLinksService().deleteExportedChatInvite(peerType, peerId, link)
                if (ok) {
                    launch { this.loadInviteLinks() }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[InviteLinksPage] Delete error")
            }
        }
        this.showDeleteConfirm = false
        this.deleteTargetLink = ""
    }

    private func copyLinkToClipboard(link: String): Unit {
        setClipboardText(link)
        this.showCopiedToast = true
        let _ = spawn {
            sleep(Duration.second * 2)
            launch { this.showCopiedToast = false }
        }
    }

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
                                this.permanentLinkSection()
                                this.createNewLinkButton()
                                this.additionalLinksSection()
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

                if (this.showRevokeConfirm) {
                    this.revokeConfirmDialog()
                }
                if (this.showDeleteConfirm) {
                    this.deleteConfirmDialog()
                }
            }
        }
        .title("Invite Links")
    }

    @Builder private func permanentLinkSection(): Unit {
        if (this.findPermanentLink().size > 0) {
            Text("PRIMARY LINK")
                .fontSize(13)
                .fontColor(0x8E8E93)
                .margin(left: 16, top: 16, bottom: 8)
                .width(100.percent)

            Column {
                Row {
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

    @Builder private func additionalLinksSection(): Unit {
        if (this.getTemporaryLinks().size > 0) {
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
                            Text("Edit")
                                .fontSize(13)
                                .fontColor(0x0088CC)
                                .padding(left: 16, right: 16, top: 6, bottom: 6)
                                .backgroundColor(0xE3F2FD)
                                .borderRadius(14)
                                .margin(left: 8)
                                .onClick({ evt2 =>
                                    this.editLink(linkData)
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
                            Text("Delete")
                                .fontSize(13)
                                .fontColor(0xFF3B30)
                                .padding(left: 16, right: 16, top: 6, bottom: 6)
                                .backgroundColor(0xFFE6E6)
                                .borderRadius(14)
                                .margin(left: 8)
                                .onClick({ evt2 =>
                                    this.deleteTargetLink = linkData.link
                                    this.showDeleteConfirm = true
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

    @Builder private func revokedLinksSection(): Unit {
        if (this.revokedLinks.size > 0) {
            Text("REVOKED LINKS")
                .fontSize(13)
                .fontColor(0x8E8E93)
                .margin(left: 16, top: 24, bottom: 8)
                .width(100.percent)

            Column {
                ForEach(this.revokedLinks.toArray(), { linkData: InviteLinkData, idx: Int64 =>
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

    @Builder private func deleteConfirmDialog(): Unit {
        Column {
            Column {
                Text("Delete Link")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .margin(bottom: 8)

                Text("Are you sure you want to delete this link from the list?")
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
                            this.showDeleteConfirm = false
                            this.deleteTargetLink = ""
                        })

                    Text("Delete")
                        .fontSize(17)
                        .fontColor(0xFF3B30)
                        .layoutWeight(1)
                        .textAlign(TextAlign.Center)
                        .onClick({ evt =>
                            this.deleteLink(this.deleteTargetLink)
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
            this.showDeleteConfirm = false
            this.deleteTargetLink = ""
        })
    }
}
