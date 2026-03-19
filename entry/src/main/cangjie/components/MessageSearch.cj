package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.*
import std.sync.*
import std.time.*
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.models.*

/**
 * MessageSearch — 消息搜索组件 (Phase I1)
 * 
 * 对应 TelegramHarmony MessageSearch (基于 messages.search API)
 * 
 * 功能:
 * - 搜索栏 (TextInput)
 * - 匹配消息列表
 * - 上下导航按钮 (prev/next)
 * - 搜索结果高亮
 */
@Component
public class MessageSearch {
    @State var searchText: String = ""
    @State var searchResults: ArrayList<SearchResultItem> = ArrayList<SearchResultItem>()
    @State var isSearching: Bool = false
    @State var currentIndex: Int64 = 0
    @State var totalResults: Int64 = 0
    @State var searchVersion: Int64 = 0
    @State var hasSearched: Bool = false

    // 回调
    var onClose: () -> Unit = { => }
    var onJumpToMessage: (Int64) -> Unit = { _msgId: Int64 => }

    /**
     * Phase P0-2: 真实搜索 — 调用 RealMessageService.searchMessages() → messages.search TL
     * 结果通过 parseMessages() 完整解析，提取 messageId/text/senderName/date
     */
    func doSearch() {
        if (this.searchText.size == 0) {
            this.searchResults = ArrayList<SearchResultItem>()
            this.totalResults = 0
            this.currentIndex = 0
            this.hasSearched = false
            return
        }

        this.isSearching = true
        let queryCopy = this.searchText

        spawn {
            try {
                let peerId = getSelectedChatId()
                let peerType = getSelectedChatPeerType()
                let svc = getRealMessageService()
                let response = svc.searchMessages(peerType, peerId, queryCopy, limit: 50)
                let currentUserId = getCurrentUserId()
                let emptyCache = HashMap<Int64, String>()
                let messages = svc.parseMessages(response, currentUserId, emptyCache)
                
                let results = ArrayList<SearchResultItem>()
                for (msg in messages) {
                    let item = SearchResultItem(
                        messageId: msg.id,
                        text: if (msg.content.size > 80) { msg.content[0..80] + "..." } else { msg.content },
                        senderName: msg.senderName,
                        date: msg.time
                    )
                    results.add(item)
                }
                
                let firstMsgId = if (results.size > 0) { results[0].messageId } else { Int64(0) }
                let totalCount = Int64(results.size)
                let curIdx = if (results.size > 0) { Int64(1) } else { Int64(0) }
                
                Hilog.info(0, "CjTelegram", "[MessageSearch] Search complete")
                
                launch {
                    this.searchResults = results
                    this.totalResults = totalCount
                    this.currentIndex = curIdx
                    this.hasSearched = true
                    this.isSearching = false
                    if (firstMsgId > 0) {
                        this.onJumpToMessage(firstMsgId)
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[MessageSearch] Search error")
                launch {
                    this.hasSearched = true
                    this.isSearching = false
                }
            }
        }
    }

    func goToNext() {
        if (this.totalResults == 0) { return }
        if (this.currentIndex < this.totalResults) {
            this.currentIndex += 1
            let idx = this.currentIndex - 1
            if (idx < Int64(this.searchResults.size)) {
                this.onJumpToMessage(this.searchResults[idx].messageId)
            }
        }
    }

    func goToPrev() {
        if (this.totalResults == 0) { return }
        if (this.currentIndex > 1) {
            this.currentIndex -= 1
            let idx = this.currentIndex - 1
            if (idx >= 0 && idx < Int64(this.searchResults.size)) {
                this.onJumpToMessage(this.searchResults[idx].messageId)
            }
        }
    }

    /**
     * Phase P0-2: 300ms 防抖调度
     * 记录 version，spawn 后 sleep 300ms，如果 version 未变则触发搜索
     */
    func scheduleSearch(version: Int64) {
        spawn {
            sleep(300 * Duration.millisecond)
            if (this.searchVersion == version) {
                this.doSearch()
            }
        }
    }

    public func build() {
        Row {
            // 搜索输入框
            TextInput(placeholder: "搜索消息...")
                .layoutWeight(1)
                .height(36)
                .fontSize(15)
                .backgroundColor(0xF2F2F7)
                .borderRadius(10)
                .padding(left: 8, right: 8)
                .onChange({ value: String =>
                    this.searchText = value
                    this.searchVersion += 1
                    if (value.size == 0) {
                        this.searchResults = ArrayList<SearchResultItem>()
                        this.totalResults = 0
                        this.currentIndex = 0
                        this.hasSearched = false
                        return
                    }
                    if (value.size >= 2) {
                        this.scheduleSearch(this.searchVersion)
                    }
                })
                .onSubmit({ _enterKey =>
                    this.doSearch()
                })

            // 搜索结果计数 + 导航
            if (this.totalResults > 0) {
                Text("${this.currentIndex}/${this.totalResults}")
                    .fontSize(13)
                    .fontColor(0x8E8E93)
                    .margin(left: 8)

                // 上一个
                Text("▲")
                    .fontSize(16)
                    .fontColor(if (this.currentIndex > 1) { 0x317AFF } else { 0xC7C7CC })
                    .margin(left: 4)
                    .onClick({ evt =>
                        this.goToPrev()
                    })

                // 下一个
                Text("▼")
                    .fontSize(16)
                    .fontColor(if (this.currentIndex < this.totalResults) { 0x317AFF } else { 0xC7C7CC })
                    .margin(left: 4)
                    .onClick({ evt =>
                        this.goToNext()
                    })
            } else if (this.isSearching) {
                LoadingProgress()
                    .width(20)
                    .height(20)
                    .color(0x317AFF)
                    .margin(left: 8)
            } else if (this.hasSearched && this.totalResults == 0) {
                Text("No messages found")
                    .fontSize(13)
                    .fontColor(0x8E8E93)
                    .margin(left: 8)
            }

            // 关闭按钮
            Text("取消")
                .fontSize(15)
                .fontColor(0x317AFF)
                .margin(left: 8)
                .onClick({ evt =>
                    this.onClose()
                })
        }
        .width(100.percent)
        .height(44)
        .padding(left: 12, right: 12)
        .backgroundColor(0xFFFFFF)
        .alignItems(VerticalAlign.Center)
    }
}

/**
 * 搜索结果项
 */
public class SearchResultItem {
    public var messageId: Int64 = 0
    public var text: String = ""
    public var senderName: String = ""
    public var date: String = ""

    public init(messageId!: Int64 = 0, text!: String = "", senderName!: String = "", date!: String = "") {
        this.messageId = messageId
        this.text = text
        this.senderName = senderName
        this.date = date
    }
}

// parseSearchResults 已被 RealMessageService.parseMessages() 替代 (Phase P0-2)
