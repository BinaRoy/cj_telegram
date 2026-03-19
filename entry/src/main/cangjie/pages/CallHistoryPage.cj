package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.{getCallService, getCallListService}
import ohos_app_cangjie_entry.services.getUserPhotoService
import ohos_app_cangjie_entry.services.setSelectedChat
import ohos_app_cangjie_entry.models.CallRecord
import std.collection.ArrayList
import std.sync.*

/**
 * 通话记录页面 (Phase K5 + T fix: auto-sync)
 * 
 * 对应 TelegramHarmony CallHistoryPage.ets
 * 
 * 功能：
 * - All / Missed 筛选
 * - 通话记录列表（头像 + 姓名 + 通话类型图标 + 时间戳）
 * - 点击通话按钮发起新通话
 * - 空列表提示
 * - 自动同步：定期从 API 刷新 + 检测 CallService 变更
 */
@Component
public class CallHistoryPage {
    @State var filterType: String = "all"  // "all" | "missed"
    @State var calls: ArrayList<CallRecord> = ArrayList<CallRecord>()
    @State var callsVersion: Int64 = 0  // 强制 UI 刷新计数器
    @Consume var pageStack: NavPathStack
    
    @State var isEditMode: Bool = false
    @State var selectedIndices: ArrayList<Int64> = ArrayList<Int64>()
    @State var deleteResult: String = ""
    @State var avatarVersion: Int64 = 0
    
    @State var showContextMenu: Bool = false
    @State var contextMenuIdx: Int64 = -1
    
    var _syncActive: Bool = false
    var _photoCallbackRegistered: Bool = false

    @State var isLoading: Bool = true
    @State var _touchDownTime: Int64 = 0
    @State var _touchIdx: Int64 = -1

    protected override func aboutToAppear(): Unit {
        Hilog.info(0, "CjTelegram", "[CallHistory] aboutToAppear — 自管理数据")
        this.registerPhotoCallback()
        this.startSyncLoop()
        let svc = getCallListService()
        svc.setCallListChangedCallback({ newCalls: ArrayList<CallRecord> =>
            let fresh = ArrayList<CallRecord>()
            for (c in newCalls) { fresh.add(c) }
            launch {
                this.calls = fresh
                this.callsVersion = this.callsVersion + 1
                this.isLoading = false
            }
        })
        this.isLoading = true
        svc.getCallList(this.filterType == "missed")
        let current = svc.getCallList()
        let fresh = ArrayList<CallRecord>()
        for (c in current) { fresh.add(c) }
        launch {
            this.calls = fresh
            this.callsVersion = this.callsVersion + 1
            this.isLoading = false
            this.triggerPhotoDownloads()
        }
    }
    
    private func registerPhotoCallback(): Unit {
        if (this._photoCallbackRegistered) { return }
        this._photoCallbackRegistered = true
        getUserPhotoService().addPhotoReadyCallback({ _userId: Int64, _dataUrl: String =>
            launch { this.avatarVersion = this.avatarVersion + 1 }
        })
    }
    
    private func triggerPhotoDownloads(): Unit {
        let userIds = ArrayList<Int64>()
        for (c in this.calls) {
            if (c.peerId > 0) { userIds.add(c.peerId) }
        }
        if (!userIds.isEmpty()) {
            getUserPhotoService().requestFullPhotosForUsers(userIds)
        }
    }
    
    protected override func aboutToDisappear(): Unit {
        Hilog.info(0, "CjTelegram", "[CallHistory] aboutToDisappear — cleaning up")
        this._syncActive = false
        getCallListService().clearCallListChangedCallback()
    }
    
    /**
     * 后台同步循环 — 作为回调机制的备用
     * 每 15 秒从 API 刷新一次，确保数据最终一致
     * 主要更新路径是通过 CallService callback，不依赖此循环
     */
    private func startSyncLoop(): Unit {
        if (this._syncActive) { return }
        this._syncActive = true
        spawn {
            Hilog.info(0, "CjTelegram", "[CallHistory] Sync loop started")
            var tickCount: Int64 = 0
            while (this._syncActive) {
                sleep(Duration.second * 5)
                tickCount = tickCount + 1
                
                try {
                    let service = getCallService()
                    
                    // 检查 flag（本地通话结束 / UpdatesManager 推送）
                    if (service.getCallHistoryNeedsRefresh()) {
                        service.clearCallHistoryNeedsRefresh()
                        sleep(Duration.second * 2)  // 等待服务器持久化
                        service.loadRealCallHistory(false)
                        // loadRealCallHistory 会通过 callback 推送
                        Hilog.info(0, "CjTelegram", "[CallHistory] Sync: refreshed via flag")
                        continue
                    }
                    
                    // 每 15 秒 (~3 ticks) 做一次 API 全量刷新
                    if (tickCount % 3 == 0) {
                        service.loadRealCallHistory(false)
                        Hilog.info(0, "CjTelegram", "[CallHistory] Sync: periodic refresh done")
                    }
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[CallHistory] Sync loop error: ${e}")
                }
            }
            Hilog.info(0, "CjTelegram", "[CallHistory] Sync loop stopped")
        }
    }

    private func toggleEditMode(): Unit {
        this.isEditMode = !this.isEditMode
        if (!this.isEditMode) {
            this.selectedIndices = ArrayList<Int64>()
            this.deleteResult = ""
        }
    }

    private func isSelected(idx: Int64): Bool {
        for (s in this.selectedIndices) {
            if (s == idx) { return true }
        }
        return false
    }

    private func toggleSelection(idx: Int64): Unit {
        let newList = ArrayList<Int64>()
        var found = false
        for (s in this.selectedIndices) {
            if (s == idx) {
                found = true
            } else {
                newList.add(s)
            }
        }
        if (!found) {
            newList.add(idx)
        }
        this.selectedIndices = newList
    }

    private func deleteSelectedRecords(): Unit {
        if (this.selectedIndices.size == 0) { return }
        let currentCalls = getCallService().getCallHistory()
        let msgIds = ArrayList<Int32>()
        for (sidx in this.selectedIndices) {
            if (sidx >= 0 && sidx < Int64(currentCalls.size)) {
                let record = currentCalls[sidx]
                if (record.msgId > 0) {
                    msgIds.add(record.msgId)
                }
            }
        }
        Hilog.info(0, "CjTelegram", "[CallHistory] Deleting records")
        let selectedCount = this.selectedIndices.size
        spawn {
            try {
                let svc = getCallListService()
                let resultMsg: String = if (msgIds.size > 0) {
                    let ok = svc.deleteCallRecords(msgIds)
                    if (ok) { "Deleted ${selectedCount} records" } else { "Failed to delete records" }
                } else {
                    "No server records to delete"
                }
                launch {
                    this.deleteResult = resultMsg
                    this.isEditMode = false
                    this.selectedIndices = ArrayList<Int64>()
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[CallHistory] Delete error")
                launch {
                    this.deleteResult = "Error"
                }
            }
        }
    }

    private func makeCall(call: CallRecord): Unit {
        let isVideo = call.mediaType == "video"
        let _ = getCallService().requestCall(call.peerId, 0, call.peerName, isVideo)
        let screenName = if (isVideo) { "VideoCallScreen" } else { "CallScreen" }
        this.pageStack.pushPathByName(screenName, "")
    }

    private func doManualRefresh(): Unit {
        let filterMissed = this.filterType == "missed"
        getCallListService().getCallList(filterMissed)
        let userIds = ArrayList<Int64>()
        for (c in getCallService().getCallHistory()) {
            if (c.peerId > 0) { userIds.add(c.peerId) }
        }
        if (!userIds.isEmpty()) {
            getUserPhotoService().requestFullPhotosForUsers(userIds)
        }
    }

    private func onFilterTabClick(newFilter: String): Unit {
        this.filterType = newFilter
        this.doManualRefresh()
    }

    private func onCallItemLongPress(call: CallRecord, idx: Int64): Unit {
        this.contextMenuIdx = idx
        this.showContextMenu = true
    }

    private func closeContextMenu(): Unit {
        this.showContextMenu = false
        this.contextMenuIdx = -1
    }

    private func getContextMenuCall(): Option<CallRecord> {
        if (this.contextMenuIdx >= 0 && this.contextMenuIdx < Int64(this.calls.size)) {
            return Some(this.calls[this.contextMenuIdx])
        }
        return None
    }

    private func isCallVisible(call: CallRecord): Bool {
        if (this.filterType == "missed") { return call.isMissed }
        return true
    }

    private func getFilteredCount(): Int64 {
        if (this.filterType == "missed") {
            var n: Int64 = 0
            for (c in this.calls) {
                if (c.isMissed) { n = n + 1 }
            }
            return n
        }
        return Int64(this.calls.size)
    }

    private func getCallTypeIcon(c: CallRecord): String {
        if (c.isMissed) { return "📵" }
        if (c.isOutgoing) { return "↗" }
        return "↙"
    }

    private func getCallTypeColor(c: CallRecord): Int64 {
        if (c.isMissed) { return 0xFF3B30 }
        return 0x34C759
    }

    private func getNameColor(c: CallRecord): Int64 {
        if (c.isMissed) { return 0xFF3B30 }
        return 0x000000
    }

    private func getCallTypeText(c: CallRecord): String {
        if (c.isMissed) { return "Missed" }
        if (c.isOutgoing) { return "Outgoing" }
        return "Incoming"
    }

    private func getAvatarColor(peerId: Int64): UInt32 {
        let colors: Array<UInt32> = [
            0xE91E63, 0x9C27B0, 0x3F51B5, 0x03A9F4,
            0x009688, 0x4CAF50, 0xFF9800, 0xFF5722
        ]
        let index = Int64(peerId % 8)
        if (index < 0) { return colors[Int64(-index)] }
        return colors[index]
    }

    private func getInitialChar(name: String): String {
        if (name.size > 0) {
            return name.toRuneArray()[0].toString()
        }
        return "?"
    }

    public func build() {
        Stack {
        Column {
            // ==================== 导航栏 ====================
            Row {
                Text(if (this.isEditMode) { "Done" } else { "Edit" })
                    .fontSize(17)
                    .fontColor(0x317AFF)
                    .fontWeight(if (this.isEditMode) { FontWeight.Bold } else { FontWeight.Regular })
                    .onClick({ evt =>
                        this.toggleEditMode()
                    })

                Text("Calls")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .layoutWeight(1)
                    .textAlign(TextAlign.Center)

                if (!this.isEditMode) {
                    Row {
                        Text("↻")
                            .fontSize(20)
                            .fontColor(0x317AFF)
                            .margin(right: 16)
                            .onClick({ evt => this.doManualRefresh() })
                        Text("👥")
                            .fontSize(20)
                            .onClick({ evt =>
                                this.pageStack.pushPathByName("TelegramCallsPage", "")
                            })
                    }
                }
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)
            .backgroundColor(0xFFFFFF)

            // ==================== 筛选标签 ====================
            Row {
                // All 标签
                Column {
                    Text("All")
                        .fontSize(15)
                        .fontColor(if (this.filterType == "all") { 0x317AFF } else { 0x8E8E93 })
                        .fontWeight(if (this.filterType == "all") { FontWeight.Medium } else { FontWeight.Regular })
                    if (this.filterType == "all") {
                        Row {}.width(40).height(2).backgroundColor(0x317AFF).borderRadius(1).margin(top: 6)
                    }
                }
                .padding(left: 24, right: 24)
                .onClick({ evt => this.onFilterTabClick("all") })

                // Missed 标签
                Column {
                    Text("Missed")
                        .fontSize(15)
                        .fontColor(if (this.filterType == "missed") { 0x317AFF } else { 0x8E8E93 })
                        .fontWeight(if (this.filterType == "missed") { FontWeight.Medium } else { FontWeight.Regular })
                    if (this.filterType == "missed") {
                        Row {}.width(40).height(2).backgroundColor(0x317AFF).borderRadius(1).margin(top: 6)
                    }
                }
                .padding(left: 24, right: 24)
                .onClick({ evt => this.onFilterTabClick("missed") })
            }
            .width(100.percent)
            .height(44)
            .justifyContent(FlexAlign.Center)
            .backgroundColor(0xFFFFFF)

            Divider().color(0xE5E5EA).strokeWidth(1)

            // ==================== 内容区域 ====================
            // 通话记录列表（CallListService），loading/empty/list 内联
            Column {
                if (this.isLoading) {
                    Column {
                        LoadingProgress().width(40).height(40)
                        Text("Loading calls...")
                            .fontSize(15)
                            .fontColor(0x8E8E93)
                            .margin(top: 12)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                } else if (this.getFilteredCount() == 0) {
                    Column {
                        Text("📞")
                            .fontSize(64)
                            .margin(bottom: 16)
                        Text("No Calls")
                            .fontSize(20)
                            .fontColor(0x8E8E93)
                        Text(if (this.filterType == "missed") { "No missed calls" } else { "Your call history is empty" })
                            .fontSize(15)
                            .fontColor(0xC7C7CC)
                            .margin(top: 8)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                } else {
                    List {
                        ForEach(this.calls.toArray(), itemGeneratorFunc: { call: CallRecord, idx: Int64 =>
                            if (this.isCallVisible(call)) {
                                ListItem {
                                    Column {
                                        Row {
                                            if (this.isEditMode) {
                                                Stack {
                                                    if (this.isSelected(idx)) {
                                                        Text("✓")
                                                            .fontSize(14)
                                                            .fontColor(0xFFFFFF)
                                                            .fontWeight(FontWeight.Bold)
                                                }
                                                }
                                                .width(24)
                                                .height(24)
                                                .borderRadius(12)
                                                .backgroundColor(if (this.isSelected(idx)) { 0x317AFF } else { 0xFFFFFF })
                                                .border(width: 2, color: if (this.isSelected(idx)) { 0x317AFF } else { 0xC7C7CC })
                                                .alignContent(Alignment.Center)
                                                .margin(right: 12)
                                                .onClick({ evt => this.toggleSelection(idx) })
                                            }

                                            if (getUserPhotoService().getUserPhotoPath(call.peerId).size > 0) {
                                                Image(getUserPhotoService().getUserPhotoPath(call.peerId))
                                                    .width(50)
                                                    .height(50)
                                                    .borderRadius(25)
                                                    .objectFit(ImageFit.Cover)
                                                    .margin(right: 12)
                                            } else {
                                                Stack {
                                                    Text(this.getInitialChar(call.peerName))
                                                        .fontSize(20)
                                                        .fontColor(0xFFFFFF)
                                                        .fontWeight(FontWeight.Medium)
                                                }
                                                .width(50)
                                                .height(50)
                                                .borderRadius(25)
                                                .backgroundColor(this.getAvatarColor(call.peerId))
                                                .margin(right: 12)
                                                .alignContent(Alignment.Center)
                                            }

                                            Column {
                                                Text(call.peerName)
                                                    .fontSize(17)
                                                    .fontColor(this.getNameColor(call))
                                                    .maxLines(1)

                                                Row {
                                                    Text(this.getCallTypeIcon(call))
                                                        .fontSize(12)
                                                        .fontColor(this.getCallTypeColor(call))
                                                        .margin(right: 4)

                                                    if (call.mediaType == "video") {
                                                        Text("📹")
                                                            .fontSize(12)
                                                            .margin(right: 4)
                                                    }

                                                    Text(this.getCallTypeText(call))
                                                        .fontSize(13)
                                                        .fontColor(0x8E8E93)
                                                        .margin(right: 6)

                                                    if (call.duration.size > 0) {
                                                        Text("(${call.duration})")
                                                            .fontSize(13)
                                                            .fontColor(0x8E8E93)
                                                            .margin(right: 6)
                                                    }

                                                    Text(call.timestamp)
                                                        .fontSize(13)
                                                        .fontColor(0xC7C7CC)
                                                }
                                                .margin(top: 2)
                                            }
                                            .alignItems(HorizontalAlign.Start)
                                            .layoutWeight(1)

                                            if (!this.isEditMode) {
                                                Column {
                                                    Text("📞")
                                                        .fontSize(20)
                                                }
                                                .width(44)
                                                .height(44)
                                                .justifyContent(FlexAlign.Center)
                                                .alignItems(HorizontalAlign.Center)
                                                .onClick({ evt => this.makeCall(call) })

                                                Text("ℹ️")
                                                    .fontSize(18)
                                                    .margin(left: 4)
                                                    .onClick({ evt =>
                                                        if (call.peerId > 0) {
                                                            setSelectedChat(call.peerId, call.peerName, "user")
                                                            this.pageStack.pushPathByName("UserProfilePage", "")
                                                        }
                                                    })
                                            }
                                        }
                                        .width(100.percent)
                                        .padding(left: 16, right: 16, top: 10, bottom: 10)
                                        .backgroundColor(if (this.isEditMode && this.isSelected(idx)) { 0xE8F0FE } else { 0xFFFFFF })
                                        .onClick({ evt =>
                                            if (this.isEditMode) {
                                                this.toggleSelection(idx)
                                            }
                                        })
                                        .onTouch({ evt =>
                                            match (evt.eventType) {
                                                case TouchType.Down =>
                                                    this._touchDownTime = evt.timestamp
                                                    this._touchIdx = idx
                                                case TouchType.Up =>
                                                    let duration = evt.timestamp - this._touchDownTime
                                                    if (duration > 500_000_000 && this._touchIdx == idx) {
                                                        this.onCallItemLongPress(call, idx)
                                                    }
                                                case _ => ()
                                            }
                                        })
                                    }
                                }
                            }
                        })
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .backgroundColor(0xF2F2F7)
                    .divider(ListDividerOptions(strokeWidth: 1, color: 0xE5E5EA, startMargin: if (this.isEditMode) { 102 } else { 78 }, endMargin: 0))
                }

                if (this.isEditMode) {
                    Column {
                        if (this.deleteResult.size > 0) {
                            Text(this.deleteResult)
                                .fontSize(13)
                                .fontColor(0x8E8E93)
                                .margin(bottom: 4)
                        }
                        Row {
                            Text("Delete (${this.selectedIndices.size})")
                                .fontSize(17)
                                .fontColor(if (this.selectedIndices.size > 0) { 0xFF3B30 } else { 0xC7C7CC })
                                .fontWeight(FontWeight.Medium)
                        }
                        .width(100.percent)
                        .height(50)
                        .justifyContent(FlexAlign.Center)
                        .backgroundColor(0xFFFFFF)
                        .onClick({ evt =>
                            if (this.selectedIndices.size > 0) {
                                this.deleteSelectedRecords()
                            }
                        })
                    }
                    .width(100.percent)
                }
            }
            .width(100.percent)
            .layoutWeight(1)
            .backgroundColor(0xF2F2F7)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xF2F2F7)
        if (this.showContextMenu) {
            Column {}
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0x33000000)
                .onClick({ evt => this.closeContextMenu() })
        }
        }
        .width(100.percent)
        .height(100.percent)
    }
}
