package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.core.mtproto.*

/**
 * Phase S9: 共享媒体页面
 * 对应 TelegramHarmony SharedMediaPage.ets
 * 
 * 功能:
 * - 按类型分类查看: 照片/视频/文件/链接/语音
 * - Tab 切换不同媒体类型
 * - 照片用网格布局，其他用列表布局
 * - 使用 messages.search 配合 inputMessagesFilter 搜索
 */
@Component
public class SharedMediaPage {
    @State var activeTab: String = "photos"  // photos, videos, files, links, voice
    @State var mediaItems: ArrayList<SharedMediaItem> = ArrayList<SharedMediaItem>()
    @State var isLoading: Bool = false
    @State var totalCount: Int32 = 0

    protected override func aboutToAppear(): Unit {
        this.loadMedia("photos")
    }

    private func loadMedia(mediaType: String): Unit {
        this.isLoading = true
        this.activeTab = mediaType
        let peerType = getSelectedChatPeerType()
        let peerId = getSelectedChatId()
        spawn {
            try {
                let msgService = getRealMessageService()
                let filterObj = this.getFilterObject(mediaType)
                let response = msgService.searchMessages(peerType, peerId, "", filterObj, 50)
                let items = ArrayList<SharedMediaItem>()
                for (tlMsg in response.messages) {
                    let item = SharedMediaItem()
                    item.messageId = Int64(tlMsg.id)
                    item.date = tlMsg.date
                    item.mediaType = mediaType
                    item.description = this.extractTLMediaDescription(tlMsg, mediaType)
                    items.add(item)
                }
                launch {
                    this.mediaItems = items
                    this.totalCount = Int32(items.size)
                    this.isLoading = false
                    Hilog.info(0, "CjTelegram", "[SharedMediaPage] Loaded ${items.size} ${mediaType} items")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[SharedMediaPage] Load failed: ${e}")
                launch { this.isLoading = false }
            }
        }
    }

    private func getFilterObject(mediaType: String): TLObject {
        if (mediaType == "photos") { return InputMessagesFilterPhotos() }
        if (mediaType == "videos") { return InputMessagesFilterVideo() }
        if (mediaType == "files") { return InputMessagesFilterDocument() }
        if (mediaType == "links") { return InputMessagesFilterUrl() }
        if (mediaType == "voice") { return InputMessagesFilterVoice() }
        return InputMessagesFilterEmpty()
    }

    private func extractTLMediaDescription(msg: TLMessage, mediaType: String): String {
        if (mediaType == "photos") { return "Photo" }
        if (mediaType == "videos") { return "Video" }
        if (mediaType == "files") { return "File" }
        if (mediaType == "links") { return msg.message }
        if (mediaType == "voice") { return "Voice message" }
        return ""
    }

    private func getMediaEntries(): Array<SharedMediaItem> {
        return this.mediaItems.toArray()
    }

    private func hasItems(): Bool {
        return this.mediaItems.size > 0
    }

    public func build() {
        NavDestination() {
            Column {
                // Tab 栏
                Row {
                    this.mediaTab("Photos", "photos")
                    this.mediaTab("Videos", "videos")
                    this.mediaTab("Files", "files")
                    this.mediaTab("Links", "links")
                    this.mediaTab("Voice", "voice")
                }
                .width(100.percent)
                .height(44)
                .padding(left: 4, right: 4)
                .justifyContent(FlexAlign.SpaceEvenly)
                .backgroundColor(0xFFFFFF)

                if (this.isLoading) {
                    Column {
                        Text("Loading...")
                            .fontSize(15)
                            .fontColor(0x8E8E93)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                } else if (!this.hasItems()) {
                    Column {
                        Text(this.getEmptyLabel())
                            .fontSize(15)
                            .fontColor(0x8E8E93)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                } else {
                    // 内容区域
                    this.mediaContent()
                }
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xF2F2F7)
        }
        .title("Shared Media")
    }

    @Builder private func mediaTab(label: String, tabKey: String): Unit {
        Text(label)
            .fontSize(13)
            .fontColor(this.getTabColor(tabKey))
            .fontWeight(this.getTabWeight(tabKey))
            .padding(left: 8, right: 8, top: 6, bottom: 6)
            .backgroundColor(this.getTabBgColor(tabKey))
            .borderRadius(12)
            .onClick({ evt =>
                this.loadMedia(tabKey)
            })
    }

    @Builder private func mediaContent(): Unit {
        List {
            ForEach(this.getMediaEntries(), { item: SharedMediaItem, idx: Int64 =>
                ListItem {
                    Row {
                        // 图标
                        Row {
                            Text(this.getMediaIcon(item.mediaType))
                                .fontSize(20)
                        }
                        .width(44)
                        .height(44)
                        .justifyContent(FlexAlign.Center)
                        .backgroundColor(0xF0F0F0)
                        .borderRadius(8)
                        .margin(right: 12)

                        // 描述
                        Column {
                            Text(item.description)
                                .fontSize(15)
                                .fontColor(0x000000)
                                .maxLines(2)
                                .textOverflow(TextOverflow.Ellipsis)
                            Text(this.formatItemDate(item.date))
                                .fontSize(12)
                                .fontColor(0x8E8E93)
                                .margin(top: 2)
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)
                    }
                    .width(100.percent)
                    .padding(left: 16, right: 16, top: 8, bottom: 8)
                }
            })
        }
        .width(100.percent)
        .layoutWeight(1)
        .backgroundColor(0xFFFFFF)
    }

    // ==================== Helper functions ====================

    private func getTabColor(key: String): Int64 {
        if (this.activeTab == key) { return 0xFFFFFF }
        return 0x333333
    }

    private func getTabWeight(key: String): FontWeight {
        if (this.activeTab == key) { return FontWeight.Bold }
        return FontWeight.Normal
    }

    private func getTabBgColor(key: String): Int64 {
        if (this.activeTab == key) { return 0x0088CC }
        return 0x00000000
    }

    private func getEmptyLabel(): String {
        return "No ${this.activeTab} shared yet"
    }

    private func getMediaIcon(mediaType: String): String {
        if (mediaType == "photos") { return "📷" }
        if (mediaType == "videos") { return "🎬" }
        if (mediaType == "files") { return "📄" }
        if (mediaType == "links") { return "🔗" }
        if (mediaType == "voice") { return "🎤" }
        return "📎"
    }

    private func formatItemDate(timestamp: Int32): String {
        if (timestamp == 0) { return "" }
        return "date: ${timestamp}"
    }
}

/**
 * 共享媒体项数据
 */
public class SharedMediaItem <: ToString {
    public var messageId: Int64 = 0
    public var date: Int32 = 0
    public var mediaType: String = ""
    public var description: String = ""

    public func toString(): String {
        return "${this.messageId}_${this.mediaType}"
    }
}
