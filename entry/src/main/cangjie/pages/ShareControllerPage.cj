package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.components.SelectablePeerComponent

/**
 * 分享控制器主页面 — 转发/分享消息到多个对话
 *
 * 对应 iOS ShareController.swift, ShareControllerNode.swift
 * 半屏弹出面板：搜索栏 + 最近对话网格 + 选中打勾 + 底部发送按钮
 */
@Component
public class ShareControllerPage {
    @Consume var pageStack: NavPathStack

    @State var targets: ArrayList<ShareTarget> = ArrayList<ShareTarget>()
    @State var selectedTargets: ArrayList<ShareTarget> = ArrayList<ShareTarget>()
    @State var searchText: String = ""
    @State var optionalMessage: String = ""
    @State var isLoading: Bool = true
    @State var isSending: Bool = false

    // 转发参数（从 getPendingForward 读取）
    private var fromPeerType: String = "user"
    private var fromPeerId: Int64 = 0
    private var messageIds: ArrayList<Int32> = ArrayList<Int32>()

    public func aboutToAppear(): Unit {
        let (ptype, pid, mids) = getPendingForward()
        this.fromPeerType = ptype
        this.fromPeerId = pid
        this.messageIds = mids
        this.loadTargets()
    }

    private func loadTargets(): Unit {
        this.isLoading = true
        spawn {
            try {
                let svc = getShareControllerService()
                let list = svc.getMergedTargetsForShare(limit: 30)
                launch {
                    this.targets = list
                    this.isLoading = false
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ShareControllerPage] Load failed: ${e}")
                launch { this.isLoading = false }
            }
        }
    }

    private func isTargetSelected(t: ShareTarget): Bool {
        for (s in this.selectedTargets) {
            if (s.peerType == t.peerType && s.peerId == t.peerId) {
                return true
            }
        }
        return false
    }

    private func toggleSelection(t: ShareTarget): Unit {
        var found = false
        let newList = ArrayList<ShareTarget>()
        for (s in this.selectedTargets) {
            if (s.peerType == t.peerType && s.peerId == t.peerId) {
                found = true
            } else {
                newList.add(s)
            }
        }
        if (!found) {
            newList.add(t)
        }
        this.selectedTargets = newList
    }

    private func getFilteredTargets(): ArrayList<ShareTarget> {
        let q = this.searchText.toAsciiLower()
        if (q.size == 0) {
            return this.targets
        }
        let result = ArrayList<ShareTarget>()
        for (t in this.targets) {
            if (t.name.toAsciiLower().contains(q)) {
                result.add(t)
            }
        }
        return result
    }

    private func doSend(): Unit {
        if (this.selectedTargets.isEmpty()) { return }
        if (this.messageIds.isEmpty()) {
            if (this.optionalMessage.isEmpty()) { return }
            this.doSendMessage()
        } else {
            this.doForward()
        }
    }

    private func doForward(): Unit {
        this.isSending = true
        let targetsCopy = ArrayList<ShareTarget>()
        for (t in this.selectedTargets) {
            targetsCopy.add(t)
        }
        let idsCopy = ArrayList<Int32>()
        for (id in this.messageIds) {
            idsCopy.add(id)
        }
        let ptype = this.fromPeerType
        let pid = this.fromPeerId
        spawn {
            try {
                let svc = getShareControllerService()
                let ok = svc.forwardToPeers(ptype, pid, idsCopy, targetsCopy)
                launch {
                    this.isSending = false
                    if (ok) {
                        this.pageStack.pop()
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ShareControllerPage] Forward failed: ${e}")
                launch { this.isSending = false }
            }
        }
    }

    private func doSendMessage(): Unit {
        this.isSending = true
        let targetsCopy = ArrayList<ShareTarget>()
        for (t in this.selectedTargets) {
            targetsCopy.add(t)
        }
        let msg = this.optionalMessage
        spawn {
            try {
                let svc = getShareControllerService()
                let ok = svc.sendToPeers(msg, targetsCopy)
                launch {
                    this.isSending = false
                    if (ok) {
                        this.pageStack.pop()
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ShareControllerPage] Send failed: ${e}")
                launch { this.isSending = false }
            }
        }
    }

    public func build() {
        NavDestination() {
            Column {
                Row {
                    Text("Cancel")
                        .fontSize(17)
                        .fontColor(0x0088CC)
                        .onClick({ _evt =>
                            this.pageStack.pop()
                        })
                    Blank()
                    Text(if (this.messageIds.isEmpty()) { "Share" } else { "Forward to..." })
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                    Blank()
                    Row {}.width(50)
                }
                .width(100.percent)
                .height(48)
                .padding(left: 16, right: 16)
                .alignItems(VerticalAlign.Center)

                TextInput(text: this.searchText, placeholder: "Search contacts...")
                    .height(36)
                    .fontSize(15)
                    .backgroundColor(0xF2F2F7)
                    .borderRadius(10)
                    .padding(left: 12, right: 12)
                    .margin(left: 16, right: 16, bottom: 8)
                    .onChange({ value: String =>
                        this.searchText = value
                    })

                if (this.isLoading) {
                    Column {
                        Text("Loading...")
                            .fontSize(14)
                            .fontColor(0x666666)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                } else {
                    Scroll {
                        Flex(wrap: FlexWrap.Wrap) {
                            ForEach(this.getFilteredTargets().toArray(), { t: ShareTarget, _idx: Int64 =>
                                Column {
                                    SelectablePeerComponent(
                                        peerId: t.peerId,
                                        displayName: t.name,
                                        avatarUrl: t.avatarLocalPath,
                                        avatarColor: t.avatarColor,
                                        isOnline: false,
                                        isSelected: this.isTargetSelected(t),
                                        compact: false,
                                        onToggleSelection: { _: Int64 =>
                                            this.toggleSelection(t)
                                        }
                                    )
                                }
                            })
                        }
                        .width(100.percent)
                    }
                    .layoutWeight(1)
                    .width(100.percent)
                }

                if (this.messageIds.size > 0) {
                    TextInput(text: this.optionalMessage, placeholder: "Add a comment...")
                        .height(40)
                        .fontSize(15)
                        .backgroundColor(0xF5F5F5)
                        .borderRadius(8)
                        .padding(left: 12, right: 12)
                        .margin(left: 16, right: 16, top: 8, bottom: 4)
                        .onChange({ value: String =>
                            this.optionalMessage = value
                        })
                }

                Button(if (this.isSending) { "Sending..." } else { "Send" })
                    .width(100.percent)
                    .height(48)
                    .margin(left: 16, right: 16, top: 8, bottom: 16)
                    .fontSize(16)
                    .fontColor(0xFFFFFF)
                    .backgroundColor(if (this.selectedTargets.isEmpty() || this.isSending) { 0xCCCCCC } else { 0x317AFF })
                    .borderRadius(24)
                    .enabled(!this.selectedTargets.isEmpty() && !this.isSending)
                    .onClick({ _evt =>
                        this.doSend()
                    })
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)
        }
        .title(if (this.messageIds.isEmpty()) { "Share" } else { "Forward" })
    }
}
