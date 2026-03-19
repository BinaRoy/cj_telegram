package ohos_app_cangjie_entry

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import std.sync.*
import std.time.*
import ohos_app_cangjie_entry.models.*
import ohos_app_cangjie_entry.viewmodels.*
import ohos_app_cangjie_entry.components.*
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.core.storage.getChatBgDisplayPath
import ohos_app_cangjie_entry.core.mtproto.{getMTProtoClient, MessagesSaveDraft}
import kit.CoreFileKit.*
import kit.AbilityKit.{Want, Flags, AbilityResult}
import ohos.business_exception.BusinessException

/**
 * 聊天详情页面（Phase H 完整版 — 全媒体收发）
 * 
 * 对应 TelegramHarmony ChatPage.ets (1,202 行)
 * 对应 Telegram-iOS ChatController (聊天室主控制器)
 * 
 * 功能:
 * - 消息列表与实时轮询同步
 * - 回复/编辑预览条
 * - 长按消息操作（回复/编辑/删除/转发）
 * - Reactions 快速反应栏
 * - 📎 附件面板（Camera/Photo/Video/File/Location/Contact/Poll/Voice）
 * - 📷 PhotoPicker 图片选择网格
 * - 🖼 ImageViewer 全屏图片查看
 * - 🎬 VideoPlayer 全屏视频播放
 * - 🎤 VoiceRecorder 语音录制
 * - 🎵 语音消息播放
 * - 📄 文件下载与打开
 * - 发送照片/文件/语音（通过 MTProto）
 */
@Component
public class ChatRoomPage {
    @Consume var pageStack: NavPathStack
    @State var chatName: String = ""
    @State var viewModel: ChatRoomViewModel = ChatRoomViewModel()
    @State var inputText: String = ""
    @State var displayMessages: ArrayList<MessageEntry> = ArrayList<MessageEntry>()
    let listScroller = Scroller()
    private var _syncActive: Bool = false
    
    // ==================== UI 状态 ====================
    
    // 快速反应栏
    @State var showQuickReaction: Bool = false
    @State var quickReactionMsgId: Int64 = 0
    
    // Phase P6-4: 回复消息跳转高亮
    @State var highlightedMessageId: Int64 = 0
    
    // 附件面板
    @State var showAttachmentPanel: Bool = false
    @State var isSendingMedia: Bool = false
    private var uploadMediaLabel: String = "Uploading..."
    
    // Phase H1.5: PhotoPicker
    @State var showPhotoPicker: Bool = false
    
    // Phase H2: ImageViewer（全屏图片查看器）
    @State var showImageViewer: Bool = false
    @State var imageViewerImages: ArrayList<ImageItem> = ArrayList<ImageItem>()
    @State var imageViewerIndex: Int64 = 0
    
    // Phase H3: VideoPlayer（全屏视频播放器）
    @State var showVideoPlayer: Bool = false
    @State var videoPlayerData: VideoData = VideoData()
    @State var isDownloadingVideo: Bool = false
    
    // Phase H4: VoiceRecorder（语音录制）
    @State var showVoiceRecorder: Bool = false
    
    // Phase H5.2: FileBrowser（文件选择器）
    @State var showFileBrowser: Bool = false
    // Phase P6-1: 视频选择模式标记（复用 FileBrowser）
    private var _videoSelectMode: Bool = false
    // Phase P6-11: 视频消息（圆形）选择模式
    private var _videoNoteMode: Bool = false
    
    // Phase I1: 消息搜索
    @State var showMessageSearch: Bool = false
    
    // Phase I2: Emoji 选择器
    @State var showEmojiPicker: Bool = false
    
    // Phase I3: 位置选择器
    @State var showLocationPicker: Bool = false
    
    // Phase I7: 输入指示器
    @State var typingIndicator: String = ""
    
    // Phase I4: 投票创建
    @State var showPollCreator: Bool = false
    @State var pollQuestion: String = ""
    @State var pollOption1: String = ""
    @State var pollOption2: String = ""
    @State var pollOption3: String = ""
    
    // 操作菜单
    @State var showActionMenu: Bool = false
    @State var actionMenuMsgId: Int64 = 0
    @State var actionMenuIsSent: Bool = false
    @State var actionMenuContent: String = ""
    @State var actionMenuSenderName: String = ""
    
    // Phase P0-1: 转发消息对话选择器
    @State var showForwardPicker: Bool = false
    @State var forwardMsgId: Int64 = 0
    @State var forwardDialogs: ArrayList<Chat> = ArrayList<Chat>()
    @State var forwardSearchText: String = ""
    
    // Chat background (verified file path)
    @State var chatBgImagePath: String = ""
    
    protected override func aboutToAppear(): Unit {
        let selectedId = getSelectedChatId()
        let selectedName = getSelectedChatName()
        let selectedPeerType = getSelectedChatPeerType()
        this.chatName = if (selectedName.size > 0) { selectedName } else { "Chat" }
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] Opening: id=${selectedId}, name=${this.chatName}, peer=${selectedPeerType}")
        
        // Verify chat bg file exists and is valid
        this.verifyChatBg()
        
        // 暂停 ChatList 轮询
        match (getChatListVM()) {
            case Some(vm) => vm.stopPolling()
            case None => ()
        }
        
        this._syncActive = true
        this.viewModel.scrollerRef = Some(this.listScroller)
        this.viewModel.initChatRoomWithPeer(selectedId, this.chatName, selectedPeerType)
        
        // Phase Q9: 恢复草稿到输入框
        let draft = getSelectedChatDraft()
        if (draft.size > 0) {
            this.inputText = draft
            Hilog.info(0, "CjTelegram", "[ChatRoomPage] Restored draft: ${draft}")
        }
        
        // Phase P5-12: 注册语音播放进度回调（驱动波形 UI 刷新）
        getVoicePlayerManager().setOnProgressUpdate({ =>
            this.refreshMessageListForVoice()
        })
        
        this.startMessageSync()
    }
    
    protected override func aboutToDisappear(): Unit {
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] aboutToDisappear - cleanup")
        this._syncActive = false
        this.viewModel.stopPolling()
        // Phase P5-12: 清除语音进度回调
        getVoicePlayerManager().clearOnProgressUpdate()
        // P5-9: Save or clear draft
        this.saveDraft()
    }

    private func verifyChatBg(): Unit {
        let bgPath = getChatBgDisplayPath()
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] verifyChatBg: path='${bgPath}'")
        if (bgPath.size == 0) {
            Hilog.info(0, "CjTelegram", "[ChatRoomPage] verifyChatBg: no bg path set")
            return
        }
        try {
            let exists = FileIo.access(bgPath)
            if (exists) {
                let st = FileIo.stat(bgPath)
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] verifyChatBg: file exists, size=${st.size}")
                if (st.size > 1000) {
                    this.chatBgImagePath = "file://" + bgPath
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] verifyChatBg: file too small (${st.size}), skipping")
                }
            } else {
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] verifyChatBg: FILE NOT FOUND at ${bgPath}")
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[ChatRoomPage] verifyChatBg error: ${e}")
        }
    }

    private func saveDraft(): Unit {
        let draftText = this.inputText
        let peerType = getSelectedChatPeerType()
        let peerId = getSelectedChatId()
        spawn {
            try {
                let client = getMTProtoClient()
                let req = MessagesSaveDraft()
                req.message = draftText
                let svc = getRealMessageService()
                req.peer = svc.buildInputPeer(peerType, peerId)
                let _ = client.sendRequest(req.toBytes())
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] Draft saved: '${draftText}'")
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] Draft save error: ${e}")
            }
        }
    }
    
    /**
     * 同步 viewModel.messageList → displayMessages
     */
    private func startMessageSync() {
        spawn {
            var lastMsgId: Int64 = -1
            var lastCount: Int64 = 0
            var lastPhotoCount: Int64 = 0
            var lastDocCount: Int64 = 0
            var lastReactionHash: Int64 = 0
            var initialScrollDone = false
            while (this._syncActive) {
                let currentMessages = this.viewModel.messageList
                let currentCount = currentMessages.size
                
                var currentLastId: Int64 = -1
                if (currentCount > 0) {
                    currentLastId = currentMessages[currentCount - 1].id
                }
                
                // 统计已下载照片/文档数量（检测下载完成）
                var photoCount: Int64 = 0
                var docCount: Int64 = 0
                for (m in currentMessages) {
                    if (m.photoLocalPath.size > 0) { photoCount += 1 }
                    if (m.documentLocalPath.size > 0) { docCount += 1 }
                }
                
                // Reaction 哈希（检测变化）
                var reactionHash: Int64 = 0
                for (m in currentMessages) {
                    for (r in m.reactions) {
                        reactionHash = reactionHash + r.count + (if (r.isSelected) { 1 } else { 0 })
                    }
                    reactionHash = reactionHash + Int64(m.reactions.size)
                }
                
                let vmName = this.viewModel.chatName
                
                let dataChanged = (currentCount != lastCount || currentLastId != lastMsgId || photoCount != lastPhotoCount || docCount != lastDocCount || reactionHash != lastReactionHash)
                if (dataChanged) {
                    computeMessageGroupPositions(currentMessages)
                    
                    let newList = ArrayList<MessageEntry>()
                    for (m in currentMessages) { newList.add(MessageEntry(m)) }
                    let needScroll = currentCount > 0 && (!initialScrollDone || currentLastId != lastMsgId)
                    let nameChanged = vmName.size > 0 && vmName != this.chatName
                    launch {
                        if (nameChanged) { this.chatName = vmName }
                        this.displayMessages = newList
                    }
                    
                    if (needScroll) {
                        sleep(Duration.millisecond * 150)
                        launch {
                            try { this.listScroller.scrollEdge(Edge.Bottom) } catch (_e: Exception) {}
                        }
                        initialScrollDone = true
                    }
                    lastCount = currentCount
                    lastMsgId = currentLastId
                    lastPhotoCount = photoCount
                    lastDocCount = docCount
                    lastReactionHash = reactionHash
                } else if (vmName.size > 0 && vmName != this.chatName) {
                    launch { this.chatName = vmName }
                }
                sleep(Duration.millisecond * 500)
            }
            Hilog.info(0, "CjTelegram", "[ChatRoomPage] Message sync stopped")
        }
    }
    
    public func build() {
        NavDestination() {
            Stack {
                Column {
                    // ==================== Phase I1: 消息搜索 + Phase K10: 通话按钮 ====================
                    Row {
                        // Phase K10: 通话按钮
                        Text("📞")
                            .fontSize(18)
                            .margin(right: 8)
                            .onClick({ evt =>
                                let chatId = getSelectedChatId()
                                let chatName = getSelectedChatName()
                                let _ = getCallService().requestCall(chatId, 0, chatName, false)
                                Hilog.info(0, "CjTelegram", "[ChatRoom] Voice call initiated")
                                this.pageStack.pushPathByName("CallScreen", "outgoing")
                            })
                        Text("📹")
                            .fontSize(18)
                            .margin(right: 16)
                            .onClick({ evt =>
                                let chatId = getSelectedChatId()
                                let chatName = getSelectedChatName()
                                let _ = getCallService().requestCall(chatId, 0, chatName, true)
                                Hilog.info(0, "CjTelegram", "[ChatRoom] Video call initiated")
                                this.pageStack.pushPathByName("VideoCallScreen", "outgoing")
                            })

                        Text("🔍 搜索消息")
                            .fontSize(14)
                            .fontColor(0x317AFF)
                            .onClick({ evt =>
                                this.showMessageSearch = !this.showMessageSearch
                            })
                    }
                    .width(100.percent)
                    .height(36)
                    .justifyContent(FlexAlign.End)
                    .padding(right: 12)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor(0xF8F8F8)

                    // Phase P0-2: 使用 MessageSearch 组件替代内联搜索栏
                    if (this.showMessageSearch) {
                        MessageSearch(
                            onClose: { =>
                                this.showMessageSearch = false
                            },
                            onJumpToMessage: { msgId: Int64 =>
                                this.scrollToMessage(msgId)
                            }
                        )
                    }

                    // ==================== Phase I7: 输入指示器 ====================
                    if (this.typingIndicator.size > 0) {
                        Row {
                            Text(this.typingIndicator)
                                .fontSize(13)
                                .fontColor(0x8E8E93)
                                .fontStyle(FontStyle.Italic)
                        }
                        .width(100.percent)
                        .height(24)
                        .padding(left: 16)
                        .alignItems(VerticalAlign.Center)
                        .backgroundColor(0xFFFFFF)
                    }

                    // ==================== Phase Q10: 置顶消息条 ====================
                    if (this.viewModel.pinnedMessageId > 0) {
                        Row {
                            Column {
                                Text("📌 Pinned Message")
                                    .fontSize(11)
                                    .fontColor(0x317AFF)
                                    .fontWeight(FontWeight.Medium)
                                Text(this.viewModel.pinnedMessageText)
                                    .fontSize(13)
                                    .fontColor(0x000000)
                                    .maxLines(1)
                                    .textOverflow(TextOverflow.Ellipsis)
                            }
                            .layoutWeight(1)
                            .alignItems(HorizontalAlign.Start)
                            
                            Text("✕")
                                .fontSize(16)
                                .fontColor(0x999999)
                                .onClick({ evt =>
                                    this.viewModel.unpinMessage()
                                })
                        }
                        .width(100.percent)
                        .padding(left: 16, right: 16, top: 8, bottom: 8)
                        .backgroundColor(0xF8F8F8)
                    }

                    // ==================== 1. 消息列表（带背景图） ====================
                    Stack {
                        if (this.chatBgImagePath.size > 0) {
                            Image(this.chatBgImagePath)
                                .width(100.percent)
                                .height(100.percent)
                                .objectFit(ImageFit.Cover)
                        }

                        List(space: 0, scroller: this.listScroller) {
                            ForEach(this.displayMessages.toArray(), { entry: MessageEntry, index: Int64 =>
                                ListItem {
                                    MessageBubble(
                                        message: entry.message,
                                        onReactionTap: { emoji: String =>
                                            this.viewModel.toggleReaction(entry.message.id, emoji)
                                        },
                                        onLongPress: { =>
                                            this.actionMenuMsgId = entry.message.id
                                            this.actionMenuIsSent = entry.message.isSent
                                            this.actionMenuContent = entry.message.content
                                            this.actionMenuSenderName = entry.message.senderName
                                            this.showQuickReaction = true
                                        },
                                        onImageTap: { msg: Message =>
                                            this.openImageViewer(msg)
                                        },
                                        onVideoTap: { msg: Message =>
                                            this.openVideoPlayer(msg)
                                        },
                                        onVoiceTap: { msg: Message =>
                                            this.toggleVoicePlayback(msg)
                                        },
                                        onFileTap: { msg: Message =>
                                            this.downloadFile(msg)
                                        },
                                        onWebUrlTap: { url: String =>
                                            this.openWebUrl(url)
                                        },
                                        onVoteTap: { msgId: Int64, optIdx: Int64 =>
                                            this.viewModel.sendVote(msgId, optIdx)
                                        },
                                        onReplyTap: { replyMsgId: Int64 =>
                                            this.jumpToReplyMessage(replyMsgId)
                                        }
                                    )
                                }
                                .backgroundColor(if (this.highlightedMessageId > 0 && entry.message.id == this.highlightedMessageId) { 0x33FFC107 } else { Color.Transparent })
                            })
                        }
                        .width(100.percent)
                        .height(100.percent)
                        .backgroundColor(Color.Transparent)
                        .scrollBar(BarState.Auto)
                        .onClick({ evt =>
                            if (this.showQuickReaction) {
                                this.showQuickReaction = false
                            }
                        })
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .backgroundColor(0xE8E6DF)
                    
                    // ==================== 2. 回复/编辑预览条 ====================
                    if (this.viewModel.replyToMsgId > 0) {
                        Row {
                            Column {
                                Text(this.viewModel.replyToSenderName)
                                    .fontSize(13)
                                    .fontWeight(FontWeight.Bold)
                                    .fontColor(0x317AFF)
                                Text(this.viewModel.replyToText)
                                    .fontSize(12)
                                    .fontColor(0x666666)
                                    .maxLines(1)
                            }
                            .layoutWeight(1)
                            .alignItems(HorizontalAlign.Start)
                            .padding(left: 12)
                            .borderWidth(0)
                            
                            Text("✕")
                                .fontSize(18)
                                .fontColor(0x999999)
                                .padding(8)
                                .onClick({ evt =>
                                    this.viewModel.cancelReply()
                                })
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 12, right: 12)
                        .backgroundColor(0xF0F8FF)
                        .alignItems(VerticalAlign.Center)
                        .borderWidth(1)
                        .borderColor(0xE0E0E0)
                    }
                    
                    if (this.viewModel.editingMsgId > 0) {
                        Row {
                            Column {
                                Text("Editing")
                                    .fontSize(13)
                                    .fontWeight(FontWeight.Bold)
                                    .fontColor(0xFF9500)
                                Text(this.viewModel.editingOriginalText)
                                    .fontSize(12)
                                    .fontColor(0x666666)
                                    .maxLines(1)
                            }
                            .layoutWeight(1)
                            .alignItems(HorizontalAlign.Start)
                            .padding(left: 12)
                            
                            Text("✕")
                                .fontSize(18)
                                .fontColor(0x999999)
                                .padding(8)
                                .onClick({ evt =>
                                    this.viewModel.cancelEdit()
                                })
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 12, right: 12)
                        .backgroundColor(0xFFF8F0)
                        .alignItems(VerticalAlign.Center)
                        .borderWidth(1)
                        .borderColor(0xE0E0E0)
                    }
                    
                    // ==================== 3. 底部输入面板 ====================
                    Row {
                        // 附件按钮
                        Text("📎")
                            .fontSize(24)
                            .padding(left: 4, right: 4)
                            .onClick({ evt =>
                                this.showAttachmentPanel = !this.showAttachmentPanel
                                this.showPhotoPicker = false
                                this.showVoiceRecorder = false
                                this.showEmojiPicker = false
                            })

                        // Emoji 按钮 (Phase I2)
                        Text("😀")
                            .fontSize(24)
                            .padding(left: 4, right: 4)
                            .onClick({ evt =>
                                this.showEmojiPicker = !this.showEmojiPicker
                                this.showAttachmentPanel = false
                                this.showPhotoPicker = false
                                this.showVoiceRecorder = false
                            })
                        
                        TextInput(text: this.inputText, placeholder: "Message...")
                            .layoutWeight(1)
                            .height(40)
                            .backgroundColor(0xF5F5F5)
                            .borderRadius(20)
                            .padding(left: 16, right: 16)
                            .onChange({ value: String =>
                                this.inputText = value
                            })
                        
                        // 发送/确认编辑 按钮
                        Button(if (this.viewModel.editingMsgId > 0) { "Save" } else { "Send" })
                            .width(60)
                            .height(40)
                            .fontSize(14)
                            .fontColor(0xFFFFFF)
                            .backgroundColor(if (this.inputText.isEmpty()) { 0xCCCCCC } else {
                                if (this.viewModel.editingMsgId > 0) { 0xFF9500 } else { 0x317AFF }
                            })
                            .borderRadius(20)
                            .margin(left: 8)
                            .enabled(!this.inputText.isEmpty())
                            .onClick({ evt =>
                                if (!this.inputText.isEmpty()) {
                                    if (this.viewModel.editingMsgId > 0) {
                                        this.viewModel.confirmEdit(this.inputText)
                                        this.inputText = ""
                                    } else {
                                        this.sendMessage()
                                    }
                                }
                            })
                    }
                    .width(100.percent)
                    .height(60)
                    .padding(left: 12, right: 12, top: 8, bottom: 8)
                    .backgroundColor(0xFFFFFF)
                    .borderWidth(1)
                    .borderColor(0xE0E0E0)
                }
                .width(100.percent)
                .height(100.percent)
                
                // ==================== 覆盖层：附件面板 ====================
                if (this.showAttachmentPanel) {
                    Column {}
                        .width(100.percent)
                        .height(100.percent)
                        .backgroundColor(0x33000000)
                        .onClick({ evt =>
                            this.showAttachmentPanel = false
                        })
                    
                    Column {
                        AttachmentPanel(
                            onSelectCamera: { =>
                                this.showAttachmentPanel = false
                                // Phase P6-2: 启动系统相机拍照，完成后用户从 PhotoPicker 选择发送
                                this.launchSystemCamera()
                            },
                            onSelectPhoto: { =>
                                this.showAttachmentPanel = false
                                this.showPhotoPicker = true
                            },
                            onSelectVideo: { =>
                                this.showAttachmentPanel = false
                                // Phase P6-1: 复用 FileBrowser 选择视频文件
                                this.showFileBrowser = true
                                this._videoSelectMode = true
                            },
                            onSelectFile: { =>
                                this.showAttachmentPanel = false
                                this.showFileBrowser = true
                            },
                            onSelectLocation: { =>
                                this.showAttachmentPanel = false
                                this.showLocationPicker = true
                            },
                            onSelectContact: { =>
                                this.showAttachmentPanel = false
                                // P7A-2: 发送联系人卡片（真实 API 调用 InputMediaContact）
                                Hilog.info(0, "CjTelegram", "[ChatRoomPage] P7A-2: Sending contact via InputMediaContact")
                                this.viewModel.sendContact("+86123456789", "User", "Name", "")
                            },
                            onSelectPoll: { =>
                                this.showAttachmentPanel = false
                                this.showPollCreator = true
                            },
                            onSelectVoice: { =>
                                this.showAttachmentPanel = false
                                this.showVoiceRecorder = true
                            },
                            onSelectVideoNote: { =>
                                this.showAttachmentPanel = false
                                this.launchVideoNoteCapture()
                            },
                            onClose: { =>
                                this.showAttachmentPanel = false
                            }
                        )
                    }
                    .width(100.percent)
                    .position(x: 0, y: 55.percent)
                }
                
                // ==================== 覆盖层：PhotoPicker ====================
                if (this.showPhotoPicker) {
                    Column {}
                        .width(100.percent)
                        .height(100.percent)
                        .backgroundColor(0x33000000)
                        .onClick({ evt =>
                            this.showPhotoPicker = false
                        })
                    
                    Column {
                        PhotoPicker(
                            maxSelect: 1,  // 当前只支持单张发送
                            onSelect: { photos: ArrayList<SelectedPhoto> =>
                                this.showPhotoPicker = false
                                if (!photos.isEmpty()) {
                                    this.sendSelectedPhoto(photos[0])
                                }
                            },
                            onClose: { =>
                                this.showPhotoPicker = false
                            }
                        )
                    }
                    .width(100.percent)
                    .position(x: 0, y: 30.percent)
                }
                
                // ==================== 覆盖层：VoiceRecorder ====================
                if (this.showVoiceRecorder) {
                    Column {}
                        .width(100.percent)
                        .height(100.percent)
                        .backgroundColor(0x33000000)
                        .onClick({ evt =>
                            this.showVoiceRecorder = false
                        })
                    
                    Column {
                        VoiceRecorder(
                            onComplete: { result: VoiceRecordResult =>
                                this.showVoiceRecorder = false
                                this.sendVoiceMessage(result)
                            },
                            onCancel: { =>
                                this.showVoiceRecorder = false
                            }
                        )
                    }
                    .width(100.percent)
                    .position(x: 0, y: 50.percent)
                }
                
                // ==================== 覆盖层：EmojiPicker (Phase I2) ====================
                if (this.showEmojiPicker) {
                    Column {}
                        .width(100.percent)
                        .height(100.percent)
                        .backgroundColor(0x33000000)
                        .onClick({ evt =>
                            this.showEmojiPicker = false
                        })

                    Column {
                        // 标题行
                        Row {
                            Text("Emoji")
                                .fontSize(17)
                                .fontWeight(FontWeight.Bold)
                            Blank()
                            Text("✕")
                                .fontSize(20)
                                .fontColor(0x8E8E93)
                                .onClick({ evt =>
                                    this.showEmojiPicker = false
                                })
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)

                        // 最近使用
                        Flex(wrap: FlexWrap.Wrap) {
                            ForEach(getRecentEmojis(), { emoji: String, _idx: Int64 =>
                                Text(emoji)
                                    .fontSize(28)
                                    .width(44)
                                    .height(44)
                                    .textAlign(TextAlign.Center)
                                    .onClick({ evt =>
                                        this.inputText = this.inputText + emoji
                                        this.showEmojiPicker = false
                                    })
                            })
                        }
                        .width(100.percent)
                        .padding(left: 8, right: 8)

                        Divider().color(0xE5E5EA).strokeWidth(1)

                        // Emoji 网格 (简化版：显示常用 emojis)
                        Scroll {
                            Flex(wrap: FlexWrap.Wrap) {
                                ForEach(getCategoryEmojis(0), { emoji: String, _idx: Int64 =>
                                    Text(emoji)
                                        .fontSize(28)
                                        .width(44)
                                        .height(44)
                                        .textAlign(TextAlign.Center)
                                        .onClick({ evt =>
                                            this.inputText = this.inputText + emoji
                                            this.showEmojiPicker = false
                                        })
                                })
                            }
                            .width(100.percent)
                            .padding(left: 8, right: 8, bottom: 20)
                        }
                        .layoutWeight(1)
                    }
                    .width(100.percent)
                    .height(320)
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(topLeft: 16, topRight: 16)
                    .position(x: 0, y: 55.percent)
                }

                // ==================== 覆盖层：PollCreator (Phase I4) ====================
                if (this.showPollCreator) {
                    Column {}
                        .width(100.percent)
                        .height(100.percent)
                        .backgroundColor(0x33000000)
                        .onClick({ evt =>
                            this.showPollCreator = false
                        })

                    Column {
                        // 标题
                        Row {
                            Text("取消")
                                .fontSize(17)
                                .fontColor(0x0088CC)
                                .onClick({ evt =>
                                    this.showPollCreator = false
                                })
                            Blank()
                            Text("New Poll")
                                .fontSize(17)
                                .fontWeight(FontWeight.Bold)
                            Blank()
                            Text("Create")
                                .fontSize(17)
                                .fontColor(0x0088CC)
                                .onClick({ evt =>
                                    this.showPollCreator = false
                                    if (this.pollQuestion.size > 0) {
                                        // P7A-3: 真实 API 调用 InputMediaPoll
                                        Hilog.info(0, "CjTelegram", "[ChatRoomPage] P7A-3: Sending poll via InputMediaPoll")
                                        let options = ArrayList<String>()
                                        if (this.pollOption1.size > 0) { options.add(this.pollOption1) }
                                        if (this.pollOption2.size > 0) { options.add(this.pollOption2) }
                                        if (this.pollOption3.size > 0) { options.add(this.pollOption3) }
                                        if (options.size >= 2) {
                                            this.viewModel.sendPoll(this.pollQuestion, options)
                                        } else {
                                            Hilog.info(0, "CjTelegram", "[ChatRoomPage] P7A-3: Need at least 2 options")
                                        }
                                        this.pollQuestion = ""
                                        this.pollOption1 = ""
                                        this.pollOption2 = ""
                                        this.pollOption3 = ""
                                    }
                                })
                        }
                        .width(100.percent)
                        .height(48)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)

                        // 问题
                        Text("QUESTION")
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                            .margin(left: 16, top: 12, bottom: 4)
                            .width(100.percent)

                        TextInput(text: this.pollQuestion, placeholder: "Ask a question...")
                            .height(44)
                            .fontSize(17)
                            .backgroundColor(0xFFFFFF)
                            .padding(left: 16, right: 16)
                            .onChange({ value: String =>
                                this.pollQuestion = value
                            })

                        // 选项
                        Text("OPTIONS")
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                            .margin(left: 16, top: 16, bottom: 4)
                            .width(100.percent)

                        Column {
                            TextInput(text: this.pollOption1, placeholder: "Option 1")
                                .height(44)
                                .fontSize(17)
                                .backgroundColor(0xFFFFFF)
                                .padding(left: 16, right: 16)
                                .onChange({ value: String =>
                                    this.pollOption1 = value
                                })
                            Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                            TextInput(text: this.pollOption2, placeholder: "Option 2")
                                .height(44)
                                .fontSize(17)
                                .backgroundColor(0xFFFFFF)
                                .padding(left: 16, right: 16)
                                .onChange({ value: String =>
                                    this.pollOption2 = value
                                })
                            Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                            TextInput(text: this.pollOption3, placeholder: "Option 3 (optional)")
                                .height(44)
                                .fontSize(17)
                                .backgroundColor(0xFFFFFF)
                                .padding(left: 16, right: 16)
                                .onChange({ value: String =>
                                    this.pollOption3 = value
                                })
                        }
                        .backgroundColor(0xFFFFFF)
                        .borderRadius(12)
                        .margin(left: 16, right: 16)
                    }
                    .width(100.percent)
                    .backgroundColor(0xF2F2F7)
                    .borderRadius(topLeft: 16, topRight: 16)
                    .position(x: 0, y: 20.percent)
                }

                // ==================== 覆盖层：LocationPicker (Phase LOC-4: 真实 GPS) ====================
                if (this.showLocationPicker) {
                    Column {}
                        .width(100.percent)
                        .height(100.percent)
                        .backgroundColor(0x33000000)
                        .onClick({ evt =>
                            this.showLocationPicker = false
                        })

                    Column {
                        LocationPicker(
                            onSendLocation: { lat: Float64, lng: Float64, name: String =>
                                this.showLocationPicker = false
                                Hilog.info(0, "CjTelegram", "[ChatRoomPage] LOC-4: Sending real GPS location")
                                this.viewModel.sendLocation(lat, lng)
                            },
                            onSendLiveLocation: { lat: Float64, lng: Float64, duration: Int64 =>
                                this.showLocationPicker = false
                                Hilog.info(0, "CjTelegram", "[ChatRoomPage] LOC-4: Sending real GPS live location")
                                this.viewModel.sendLiveLocation(lat, lng, Int32(duration))
                            },
                            onClose: { =>
                                this.showLocationPicker = false
                            }
                        )
                    }
                    .width(100.percent)
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(topLeft: 16, topRight: 16)
                    .position(x: 0, y: 20.percent)
                }

                // ==================== 覆盖层：发送中指示器 ====================
                if (this.isSendingMedia) {
                    Column {
                        Column {
                            LoadingProgress()
                                .width(32)
                                .height(32)
                                .color(0xFFFFFF)
                            Text(this.uploadMediaLabel)
                                .fontSize(14)
                                .fontColor(0xFFFFFF)
                                .margin(top: 8)
                        }
                        .padding(16)
                        .backgroundColor(0xCC000000)
                        .borderRadius(12)
                        .justifyContent(FlexAlign.Center)
                        .alignItems(HorizontalAlign.Center)
                    }
                    .width(100.percent)
                    .height(100.percent)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .backgroundColor(Color.Transparent)
                }
                
                // ==================== 覆盖层：视频下载中指示器 ====================
                if (this.isDownloadingVideo) {
                    Column {
                        Row {
                            Text("Downloading video...")
                                .fontSize(14)
                                .fontColor(0xFFFFFF)
                                .padding(left: 16, right: 16, top: 8, bottom: 8)
                        }
                        .backgroundColor(0x66000000)
                        .borderRadius(8)
                    }
                    .width(100.percent)
                    .height(100.percent)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                }
                
                // ==================== 覆盖层：快速反应栏 ====================
                if (this.showQuickReaction) {
                    Column {}
                        .width(100.percent)
                        .height(100.percent)
                        .backgroundColor(0x33000000)
                        .onClick({ evt =>
                            this.showQuickReaction = false
                        })
                    
                    Column {
                        // 快速反应栏
                        QuickReactionBar(
                            onSelectReaction: { emoji: String =>
                                this.viewModel.toggleReaction(this.actionMenuMsgId, emoji)
                                this.showQuickReaction = false
                            },
                            onClose: { =>
                                this.showQuickReaction = false
                            }
                        )
                        
                        // 操作菜单
                        Column {
                            // 回复
                            Row {
                                Text("↩ Reply")
                                    .fontSize(16)
                                    .fontColor(0x000000)
                            }
                            .width(100.percent)
                            .height(44)
                            .padding(left: 16)
                            .alignItems(VerticalAlign.Center)
                            .onClick({ evt =>
                                this.showQuickReaction = false
                                this.viewModel.setReplyTo(this.actionMenuMsgId, this.actionMenuContent, this.actionMenuSenderName)
                            })
                            
                            // 编辑（仅自己的消息）
                            if (this.actionMenuIsSent) {
                                Row {
                                    Text("✏ Edit")
                                        .fontSize(16)
                                        .fontColor(0x000000)
                                }
                                .width(100.percent)
                                .height(44)
                                .padding(left: 16)
                                .alignItems(VerticalAlign.Center)
                                .onClick({ evt =>
                                    this.showQuickReaction = false
                                    this.viewModel.startEditing(this.actionMenuMsgId, this.actionMenuContent)
                                    this.inputText = this.actionMenuContent
                                })
                            }
                            
                            // Phase Q10: 置顶
                            Row {
                                Text(if (this.viewModel.pinnedMessageId == this.actionMenuMsgId) { "📌 Unpin" } else { "📌 Pin" })
                                    .fontSize(16)
                                    .fontColor(0x000000)
                            }
                            .width(100.percent)
                            .height(44)
                            .padding(left: 16)
                            .alignItems(VerticalAlign.Center)
                            .onClick({ evt =>
                                this.showQuickReaction = false
                                if (this.viewModel.pinnedMessageId == this.actionMenuMsgId) {
                                    this.viewModel.unpinMessage()
                                } else {
                                    this.viewModel.pinMessage(this.actionMenuMsgId, this.actionMenuContent)
                                }
                            })

                            // Phase P0-1: 转发
                            Row {
                                Text("↗ Forward")
                                    .fontSize(16)
                                    .fontColor(0x000000)
                            }
                            .width(100.percent)
                            .height(44)
                            .padding(left: 16)
                            .alignItems(VerticalAlign.Center)
                            .onClick({ evt =>
                                this.showQuickReaction = false
                                this.forwardMsgId = this.actionMenuMsgId
                                this.loadForwardDialogs()
                                this.showForwardPicker = true
                            })

                            // 删除
                            Row {
                                Text("🗑 Delete")
                                    .fontSize(16)
                                    .fontColor(0xFF3B30)
                            }
                            .width(100.percent)
                            .height(44)
                            .padding(left: 16)
                            .alignItems(VerticalAlign.Center)
                            .onClick({ evt =>
                                this.showQuickReaction = false
                                this.viewModel.deleteMessage(this.actionMenuMsgId)
                            })
                        }
                        .width(90.percent)
                        .backgroundColor(0xFFFFFF)
                        .borderRadius(12)
                        .margin(top: 8)
                    }
                    .width(100.percent)
                    .position(x: 0, y: 30.percent)
                    .alignItems(HorizontalAlign.Center)
                }
                
                // ==================== 全屏覆盖：ImageViewer ====================
                if (this.showImageViewer) {
                    ImageViewer(
                        images: this.imageViewerImages,
                        initialIndex: this.imageViewerIndex,
                        onClose: { =>
                            this.showImageViewer = false
                        }
                    )
                }
                
                // ==================== 全屏覆盖：VideoPlayer ====================
                if (this.showVideoPlayer) {
                    VideoPlayer(
                        video: this.videoPlayerData,
                        onClose: { =>
                            this.showVideoPlayer = false
                        }
                    )
                }
                
                // ==================== 覆盖层：FileBrowser（文件选择器） ====================
                if (this.showFileBrowser) {
                    // 半透明背景
                    Column {}
                        .width(100.percent)
                        .height(100.percent)
                        .backgroundColor(0x80000000)
                        .onClick({ evt =>
                            this.showFileBrowser = false
                        })
                    
                    FileBrowser(
                        filesDir: getAppFilesDir(),
                        onSelect: { path: String, name: String, mime: String =>
                            this.showFileBrowser = false
                            // Phase P6-11: 视频消息（圆形）模式 → sendSelectedVideoNote
                            if (this._videoNoteMode && (mime.contains("video") || name.contains(".mp4") || name.contains(".mov"))) {
                                this._videoNoteMode = false
                                this._videoSelectMode = false
                                this.sendSelectedVideoNote(path, name)
                            // Phase P6-1: 视频选择模式 → sendSelectedVideo
                            } else if (this._videoSelectMode && (mime.contains("video") || name.contains(".mp4") || name.contains(".mov"))) {
                                this._videoSelectMode = false
                                this.sendSelectedVideo(path, name, mime)
                            } else {
                                this._videoSelectMode = false
                                this._videoNoteMode = false
                                this.sendSelectedFile(path, name, mime)
                            }
                        },
                        onClose: { =>
                            this.showFileBrowser = false
                            this._videoSelectMode = false
                            this._videoNoteMode = false
                        }
                    )
                }
                
                // ==================== 覆盖层：Forward Target Picker (Phase P0-1) ====================
                if (this.showForwardPicker) {
                    Column {}
                        .width(100.percent)
                        .height(100.percent)
                        .backgroundColor(0x33000000)
                        .onClick({ evt =>
                            this.showForwardPicker = false
                            this.forwardSearchText = ""
                        })
                    
                    Column {
                        // 标题行
                        Row {
                            Text("取消")
                                .fontSize(17)
                                .fontColor(0x0088CC)
                                .onClick({ evt =>
                                    this.showForwardPicker = false
                                    this.forwardSearchText = ""
                                })
                            Blank()
                            Text("Forward to...")
                                .fontSize(17)
                                .fontWeight(FontWeight.Bold)
                            Blank()
                            Row {}.width(50)
                        }
                        .width(100.percent)
                        .height(48)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)

                        // 搜索框
                        TextInput(text: this.forwardSearchText, placeholder: "Search chats...")
                            .height(36)
                            .fontSize(15)
                            .backgroundColor(0xF2F2F7)
                            .borderRadius(10)
                            .padding(left: 12, right: 12)
                            .margin(left: 16, right: 16, bottom: 8)
                            .onChange({ value: String =>
                                this.forwardSearchText = value
                            })

                        // 对话列表
                        List(space: 0) {
                            ForEach(this.getFilteredForwardDialogs(), { entry: ChatEntry, _idx: Int64 =>
                                ListItem {
                                    Row {
                                        // 头像圆形
                                        Column {
                                            Text(entry.chat.avatarText)
                                                .fontSize(16)
                                                .fontColor(0xFFFFFF)
                                                .fontWeight(FontWeight.Bold)
                                        }
                                        .width(44)
                                        .height(44)
                                        .borderRadius(22)
                                        .backgroundColor(entry.chat.avatarColor)
                                        .justifyContent(FlexAlign.Center)
                                        .alignItems(HorizontalAlign.Center)
                                        .margin(right: 12)
                                        
                                        // 名称 + 最后消息预览
                                        Column {
                                            Text(entry.chat.name)
                                                .fontSize(16)
                                                .fontWeight(FontWeight.Medium)
                                                .fontColor(0x000000)
                                                .maxLines(1)
                                            if (entry.chat.lastMessage.size > 0) {
                                                Text(entry.chat.lastMessage)
                                                    .fontSize(13)
                                                    .fontColor(0x8E8E93)
                                                    .maxLines(1)
                                                    .margin(top: 2)
                                            }
                                        }
                                        .alignItems(HorizontalAlign.Start)
                                        .layoutWeight(1)
                                    }
                                    .width(100.percent)
                                    .padding(left: 16, right: 16, top: 10, bottom: 10)
                                    .onClick({ evt =>
                                        this.executeForward(entry.chat)
                                    })
                                }
                            })
                        }
                        .layoutWeight(1)
                        .divider(ListDividerOptions(strokeWidth: 1, color: 0xE5E5EA, startMargin: 72, endMargin: 0))
                    }
                    .width(100.percent)
                    .height(75.percent)
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(topLeft: 16, topRight: 16)
                    .position(x: 0, y: 25.percent)
                }
            }
            .width(100.percent)
            .height(100.percent)
        }
        .title(this.chatName)
        .backgroundColor(0xFFFFFF)
        .onBackPressed({ =>
            this._syncActive = false
            this.viewModel.stopPolling()
            
            let chatIdCopy = this.viewModel.chatId
            let peerTypeCopy = this.viewModel.peerType
            let msgList = this.viewModel.messageList
            spawn {
                var waitCount = 0
                while (this.viewModel.isPollingBusy() && waitCount < 50) {
                    sleep(Duration.millisecond * 100)
                    waitCount += 1
                }
                if (waitCount > 0) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] Waited ${waitCount * 100}ms for polling to finish")
                }
                sleep(Duration.millisecond * 500)
                
                // 标记已读
                if (!msgList.isEmpty()) {
                    let maxId = Int32(msgList[msgList.size - 1].id)
                    try {
                        let svc = getRealMessageService()
                        svc.markAsRead(peerTypeCopy, chatIdCopy, maxId)
                    } catch (e: Exception) {
                        Hilog.info(0, "CjTelegram", "[ChatRoomPage] markAsRead failed: ${e}")
                    }
                }
                // 恢复聊天列表
                match (getChatListVM()) {
                    case Some(vm) =>
                        try {
                            let chatListService = getRealChatListService()
                            let dialogs = chatListService.getDialogs()
                            if (!dialogs.isEmpty()) {
                                vm.chatList = dialogs
                            }
                        } catch (e: Exception) {
                            Hilog.info(0, "CjTelegram", "[ChatRoomPage] Dialog reload failed: ${e}")
                        }
                        vm.startPolling()
                    case None => ()
                }
            }
            false
        })
    }
    
    // ==================== 消息发送 ====================
    
    func sendMessage(): Unit {
        let content = this.inputText
        this.viewModel.sendMessage(content)
        this.inputText = ""
        this.scrollToBottom()
    }

    func scrollToBottom(): Unit {
        let count = this.viewModel.messageList.size
        if (count > 0) {
            try { this.listScroller.scrollEdge(Edge.Bottom) } catch (_e: Exception) {}
        }
    }
    
    // ==================== Phase H1.5: 照片选择与发送 ====================
    
    /**
     * 发送选中的照片
     */
    func sendSelectedPhoto(photo: SelectedPhoto): Unit {
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] Sending selected photo: ${photo.uri}")
        let capturedCaption = this.inputText
        this.isSendingMedia = true
        this.uploadMediaLabel = "Sending photo..."
        this.inputText = ""
        spawn {
            try {
                var realPath = photo.uri
                if (realPath.startsWith("file://")) {
                    realPath = realPath[7..]
                }
                let photoData = readFileBytes(realPath)
                if (photoData.size > 0) {
                    this.viewModel.sendPhoto(photoData, photo.fileName, capturedCaption)
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] Empty photo file")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] Send photo error: ${e}")
            }
            launch { this.isSendingMedia = false }
        }
    }
    
    /**
     * Phase P6-1: 发送用户选择的视频文件
     * 使用 ChatRoomViewModel.sendVideo() → RealMessageService.sendVideo()
     */
    func sendSelectedVideo(filePath: String, fileName: String, mimeType: String): Unit {
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] Sending video: ${fileName} (${mimeType})")
        let capturedCaption = this.inputText
        this.isSendingMedia = true
        this.uploadMediaLabel = "Sending video..."
        this.inputText = ""
        spawn {
            try {
                let fileData = readFileBytes(filePath)
                if (fileData.size > 0) {
                    let mime = if (mimeType.contains("video")) { mimeType } else { "video/mp4" }
                    this.viewModel.sendVideo(fileData, fileName, mime, 0.0, 0, 0, capturedCaption)
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] Video sent: ${fileName} (${fileData.size} bytes)")
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] Video file is empty: ${filePath}")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] Video send error: ${e}")
            }
            launch { this.isSendingMedia = false }
        }
    }

    /**
     * Phase P6-11: 启动视频消息（圆形 Video Note）录制
     * 
     * 使用系统相机录制视频，返回后通过 FileBrowser 选择视频
     * 选择的视频将作为 roundMessage 发送
     */
    private func launchVideoNoteCapture(): Unit {
        match (getGlobalAbilityContext()) {
            case Some(ctx) =>
                let want = Want(
                    action: "ohos.want.action.videoCapture"
                )
                try {
                    ctx.startAbility(want)
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-11: Launched system camera for video note")
                    this.showFileBrowser = true
                    this._videoNoteMode = true
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-11: Video capture launch failed: ${e}")
                    this.showFileBrowser = true
                    this._videoNoteMode = true
                }
            case None =>
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-11: No ability context, fallback to FileBrowser")
                this.showFileBrowser = true
                this._videoNoteMode = true
        }
    }

    /**
     * Phase P6-11: 发送用户选择的视频作为圆形视频消息 (Video Note)
     * 使用 ChatRoomViewModel.sendVideoNote() → RealMessageService.sendVideoNote(roundMessage=true)
     */
    func sendSelectedVideoNote(filePath: String, fileName: String): Unit {
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] Sending video note: ${fileName}")
        this.isSendingMedia = true
        this.uploadMediaLabel = "Sending video note..."
        spawn {
            try {
                let fileData = readFileBytes(filePath)
                if (fileData.size > 0) {
                    this.viewModel.sendVideoNote(fileData, fileName, 0.0)
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] Video note sent: ${fileName} (${fileData.size} bytes)")
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] Video note file is empty: ${filePath}")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] Video note send error: ${e}")
            }
            launch { this.isSendingMedia = false }
        }
    }

    /**
     * 发送用户从 FileBrowser 选择的文件
     */
    func sendSelectedFile(filePath: String, fileName: String, mimeType: String): Unit {
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] Sending file: ${fileName} (${mimeType})")
        let capturedCaption = this.inputText
        this.isSendingMedia = true
        this.uploadMediaLabel = "Sending file..."
        this.inputText = ""
        spawn {
            try {
                let fileData = readFileBytes(filePath)
                if (fileData.size > 0) {
                    this.viewModel.sendDocument(fileData, fileName, mimeType, capturedCaption)
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] File sent: ${fileName} (${fileData.size} bytes)")
                } else {
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] File is empty: ${filePath}")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] File send error: ${e}")
            }
            launch { this.isSendingMedia = false }
        }
    }
    
    // ==================== Phase H4: 语音消息发送 ====================
    
    /**
     * 发送语音消息
     */
    func sendVoiceMessage(result: VoiceRecordResult): Unit {
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] Sending voice: ${result.duration}s, file=${result.filePath}")
        this.isSendingMedia = true
        this.uploadMediaLabel = "Sending voice..."
        spawn {
            try {
                if (result.filePath.size > 0) {
                    let voiceData = readFileBytes(result.filePath)
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] Voice file read: ${voiceData.size} bytes")
                    if (voiceData.size > 0) {
                        let waveformBytes = encodeWaveform5bit(result.waveform)
                        this.viewModel.sendVoice(voiceData, "voice_${result.duration}s.wav", result.duration, waveformBytes)
                        Hilog.info(0, "CjTelegram", "[ChatRoomPage] Voice sent via sendVoice")
                    } else {
                        Hilog.info(0, "CjTelegram", "[ChatRoomPage] Voice file is empty")
                    }
                    try { FileIo.unlink(result.filePath) } catch (_e: Exception) {}
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] Voice send error: ${e}")
            }
            launch { this.isSendingMedia = false }
        }
    }

    private func encodeWaveform5bit(samples: ArrayList<Int32>): Array<Byte> {
        if (samples.size == 0) { return Array<Byte>(0, repeat: 0) }
        let totalBits: Int64 = samples.size * 5
        let byteCount: Int64 = (totalBits + 7) / 8
        let result = Array<Byte>(byteCount, repeat: 0)
        var bitPos: Int32 = 0
        for (s in samples) {
            var val5: Int32 = s
            if (val5 > 31) { val5 = 31 }
            if (val5 < 0) { val5 = 0 }
            let byteIdx: Int32 = bitPos / 8
            let bitOff: Int32 = bitPos % 8
            let existing0: Int32 = Int32(result[Int64(byteIdx)]) & 0xFF
            result[Int64(byteIdx)] = UInt8((existing0 | (val5 << bitOff)) & 0xFF)
            if (bitOff + 5 > 8 && Int64(byteIdx + 1) < result.size) {
                let existing1: Int32 = Int32(result[Int64(byteIdx + 1)]) & 0xFF
                result[Int64(byteIdx + 1)] = UInt8((existing1 | (val5 >> (8 - bitOff))) & 0xFF)
            }
            bitPos += 5
        }
        return result
    }
    
    // ==================== Phase H2: 全屏图片查看 ====================
    
    /**
     * 打开 ImageViewer（Phase P5-14: 先用中等尺寸打开，后台下载全分辨率替换）
     * 收集当前聊天中所有照片消息，定位到点击的那张
     */
    func openImageViewer(msg: Message): Unit {
        let images = ArrayList<ImageItem>()
        var targetIndex: Int64 = 0
        var idx: Int64 = 0
        
        // 收集需要升级为全分辨率的照片
        let photosNeedFullRes = ArrayList<Message>()
        
        for (m in this.viewModel.messageList) {
            if (m.messageType == "photo" && m.photoLocalPath.size > 0) {
                let item = ImageItem(
                    url: m.photoLocalPath,
                    photoId: m.photoId,
                    caption: if (m.content.size > 0 && m.content != m.mediaDescription) { m.content } else { "" }
                )
                images.add(item)
                if (m.id == msg.id) {
                    targetIndex = idx
                }
                // Phase P5-14: 如果当前路径是 _m 尺寸，标记需要全分辨率
                if (m.photoLocalPath.contains("_m.jpg")) {
                    photosNeedFullRes.add(m)
                }
                idx += 1
            }
        }
        
        if (images.isEmpty()) { return }
        
        this.imageViewerImages = images
        this.imageViewerIndex = targetIndex
        this.showImageViewer = true
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] ImageViewer: ${images.size} photos, index=${targetIndex}")
        
        // Phase P5-14: 后台下载全分辨率照片（优先下载当前查看的那张）
        if (photosNeedFullRes.size > 0) {
            spawn {
                for (m in photosNeedFullRes) {
                    let fullResUri = this.viewModel.downloadFullResPhoto(m)
                    if (fullResUri.size > 0) {
                        m.photoLocalPath = fullResUri
                        let photoId = m.photoId
                        let uri = fullResUri
                        launch {
                            for (img in this.imageViewerImages) {
                                if (img.photoId == photoId) {
                                    img.url = uri
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    
    // ==================== Phase H3: 全屏视频播放 ====================
    
    /**
     * 打开 VideoPlayer
     * 
     * 流程（匹配 TelegramHarmony handleVideoTap）:
     * 1. documentLocalPath 存储的是缩略图（thumbnail），不是视频文件
     * 2. 通过 ViewModel.downloadVideoForPlayback 下载完整视频（会暂停轮询避免 MTProto 冲突）
     * 3. 下载完成后用 ArkUI Video 组件播放
     */
    func openVideoPlayer(msg: Message): Unit {
        let thumbnailPath = msg.documentLocalPath  // 缩略图路径（可能为空）
        let caption = if (msg.content.size > 0 && msg.content != msg.mediaDescription) { msg.content } else { "" }
        let msgDuration = msg.videoDuration
        
        if (msg.documentId == 0) {
            Hilog.info(0, "CjTelegram", "[ChatRoomPage] No documentId for video, cannot download")
            let video = VideoData(url: "", duration: msgDuration, thumbnailUrl: thumbnailPath, caption: caption)
            this.videoPlayerData = video
            this.showVideoPlayer = true
            return
        }
        
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] Opening video: docId=${msg.documentId}, size=${msg.documentSize}, thumb=${thumbnailPath}")
        this.isDownloadingVideo = true
        
        // 在 spawn 前捕获所有需要的值到 let 常量
        let msgDocId = msg.documentId
        let msgAccessHash = msg.documentAccessHash
        let msgFileRef = msg.documentFileReference
        let msgDcId = msg.documentDcId
        let msgSize = msg.documentSize
        let msgThumb = thumbnailPath
        let msgCaption = caption
        
        spawn {
            let videoUri = this.viewModel.downloadVideoForPlayback(
                msgDocId, msgAccessHash, msgFileRef, msgDcId, msgSize
            )
            
            let video = VideoData(
                url: videoUri,
                duration: msgDuration,
                thumbnailUrl: msgThumb,
                caption: msgCaption
            )
            
            if (videoUri.size > 0) {
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] VideoPlayer opened with: ${videoUri}")
            } else {
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] VideoPlayer opened without video (download failed)")
            }
            
            launch {
                this.isDownloadingVideo = false
                this.videoPlayerData = video
                this.showVideoPlayer = true
            }
        }
    }
    
    // ==================== Phase P5-12: 语音播放（增强版）====================
    
    /**
     * Phase P5-12: 切换语音消息播放/暂停
     * 增强: 如果语音文件未下载，先下载再播放
     */
    func toggleVoicePlayback(msg: Message): Unit {
        let player = getVoicePlayerManager()
        
        // 如果正在播放同一条消息 → 直接切换暂停/恢复
        if (player.currentMessageId == msg.id) {
            player.play(msg.id, msg.documentLocalPath, msg.audioDuration)
            this.refreshMessageListForVoice()
            return
        }
        
        // 如果文件已下载 → 直接播放
        if (msg.documentLocalPath.size > 0) {
            player.play(msg.id, msg.documentLocalPath, msg.audioDuration)
            this.refreshMessageListForVoice()
            Hilog.info(0, "CjTelegram", "[ChatRoom] Voice play: msgId=${msg.id}, duration=${msg.audioDuration}")
            return
        }
        
        // 文件未下载 → 先下载再播放
        if (msg.documentId == 0) { return }
        Hilog.info(0, "CjTelegram", "[ChatRoom] Voice download needed: msgId=${msg.id}")
        this.refreshMessageListForVoice()
        
        let msgId = msg.id
        let duration = msg.audioDuration
        spawn {
            this.viewModel.downloadVoiceForMessage(msg)
            if (msg.documentLocalPath.size > 0) {
                let p = getVoicePlayerManager()
                p.play(msgId, msg.documentLocalPath, duration)
                Hilog.info(0, "CjTelegram", "[ChatRoom] Voice auto-play after download: msgId=${msgId}")
            } else {
                Hilog.info(0, "CjTelegram", "[ChatRoom] Voice download failed, no local path for msgId=${msgId}")
            }
            launch { this.refreshMessageListForVoice() }
        }
    }
    
    /**
     * Phase P5-12: 轻量级消息列表刷新（触发波形重绘）
     */
    private func refreshMessageListForVoice(): Unit {
        let updatedList = ArrayList<Message>()
        for (m in this.viewModel.messageList) { updatedList.add(m) }
        this.viewModel.messageList = updatedList
    }
    
    // ==================== Phase H5: 文件下载 ====================
    
    /**
     * 下载文档/文件消息 或 打开已下载文件
     */
    func downloadFile(msg: Message): Unit {
        if (msg.documentId == 0) { return }
        
        // 已下载 → 使用系统应用打开
        if (msg.documentLocalPath.size > 0) {
            Hilog.info(0, "CjTelegram", "[ChatRoomPage] Opening file: ${msg.documentLocalPath}")
            this.openFileWithSystem(msg.documentLocalPath, msg.documentMimeType)
            return
        }
        
        // 正在下载中 → 忽略重复点击
        if (msg.isFileDownloading) { return }
        
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] Downloading file: docId=${msg.documentId}")
        spawn {
            this.viewModel.downloadDocumentForMessage(msg)
        }
    }
    
    /**
     * 使用系统应用打开文件
     * 通过 startAbility + Want 拉起文件处理应用
     */
    private func openFileWithSystem(fileUri: String, mimeType: String): Unit {
        match (getGlobalAbilityContext()) {
            case Some(ctx) =>
                // 将 MIME 类型映射为 UTD（Uniform Type Descriptor）
                let utdType = this.mimeToUtdType(mimeType)
                
                let want = Want(
                    flags: Flags.FLAG_AUTH_READ_URI_PERMISSION,
                    uri: fileUri,
                    action: "ohos.want.action.viewData",
                    dataType: utdType
                )
                
                try {
                    ctx.startAbility(want)
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] startAbility: ${fileUri} (${utdType})")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] openFile failed: ${e}")
                }
            case None =>
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] No context for openFile")
        }
    }
    
    /**
     * MIME 类型 → UTD type 映射
     */
    private func mimeToUtdType(mime: String): String {
        if (mime.contains("pdf")) { return "general.pdf" }
        if (mime.contains("image")) { return "general.image" }
        if (mime.contains("video")) { return "general.video" }
        if (mime.contains("audio")) { return "general.audio" }
        if (mime.contains("text")) { return "general.plain-text" }
        if (mime.contains("zip") || mime.contains("rar") || mime.contains("7z")) { return "general.archive" }
        if (mime.contains("word") || mime.contains("doc")) { return "general.composite-content" }
        if (mime.contains("sheet") || mime.contains("xls")) { return "general.composite-content" }
        if (mime.contains("presentation") || mime.contains("ppt")) { return "general.composite-content" }
        return "general.object"
    }
    
    // ==================== Phase P2-3: 网页链接打开 ====================

    // ==================== Phase P6-4: 跳转到回复消息 ====================
    
    /**
     * 滚动到指定消息 ID 并高亮
     * 
     * 1. 在 displayMessages 中查找目标消息索引
     * 2. 如果找到：平滑滚动到该索引并高亮 1.5 秒
     * 3. 如果未找到：目标消息不在当前加载范围（暂不支持跨范围加载）
     */
    private func jumpToReplyMessage(targetMsgId: Int64): Unit {
        if (targetMsgId <= 0) { return }
        
        // 在当前显示列表中查找
        var targetIndex: Int64 = -1
        let msgs = this.displayMessages
        var idx: Int64 = 0
        while (idx < msgs.size) {
            if (msgs[idx].message.id == targetMsgId) {
                targetIndex = idx
                break
            }
            idx += 1
        }
        
        if (targetIndex >= 0) {
            // 找到了 — 平滑滚动到目标位置
            try {
                this.listScroller.scrollToIndex(Int32(targetIndex), smooth: true)
            } catch (_e: Exception) {}
            
            // 设置高亮 → 1.5 秒后清除
            this.highlightedMessageId = targetMsgId
            let _ = spawn {
                sleep(Duration.millisecond * 1500)
                launch { this.highlightedMessageId = 0 }
            }
        } else {
            Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-4: Reply target not in loaded messages")
        }
    }
    
    // ==================== Phase P6-2: 系统相机启动 ====================

    /**
     * 启动系统相机拍照并直接发送
     * 
     * 使用 startAbilityForResult 拉起系统相机，拍照完成后从回调中获取照片 URI，
     * 读取照片数据后直接发送，无需经过 PhotoPicker。
     */
    private func launchSystemCamera(): Unit {
        match (getGlobalAbilityContext()) {
            case Some(ctx) =>
                let want = Want(
                    action: "ohos.want.action.imageCapture"
                )
                try {
                    ctx.startAbilityForResult(want, { err: Option<BusinessException>, data: Option<AbilityResult> =>
                        match (err) {
                            case Some(e) =>
                                Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-2: Camera error: ${e.message}")
                                launch { this.showPhotoPicker = true }
                            case None =>
                                match (data) {
                                    case Some(result) =>
                                        this.handleCameraResult(result)
                                    case None =>
                                        Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-2: Camera returned no data")
                                        launch { this.showPhotoPicker = true }
                                }
                        }
                    })
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-2: Launched system camera")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-2: Camera launch failed: ${e}")
                    this.showPhotoPicker = true
                }
            case None =>
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-2: No ability context for camera")
                this.showPhotoPicker = true
        }
    }

    /**
     * 处理相机拍照返回结果
     * resultCode == 0 表示拍照成功，从 want.uri 获取照片路径并发送
     */
    private func handleCameraResult(result: AbilityResult): Unit {
        if (result.resultCode != 0) {
            Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-2: Camera cancelled or failed, resultCode=${result.resultCode}")
            return
        }

        let photoUri = result.want.uri
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-2: Camera result URI: ${photoUri}")

        if (photoUri.size == 0) {
            Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-2: Camera returned empty URI, fallback to PhotoPicker")
            launch { this.showPhotoPicker = true }
            return
        }

        this.uploadMediaLabel = "Sending photo..."
        launch { this.isSendingMedia = true }
        spawn {
            this.processCameraPhoto(photoUri)
        }
    }

    /**
     * 读取相机拍摄的照片并发送
     * 支持 file:// 和 datashare:// 两种 URI 格式
     */
    private func processCameraPhoto(photoUri: String): Unit {
        try {
            var filePath = photoUri
            if (filePath.startsWith("file://")) {
                filePath = filePath[7..]
            }

            let cacheDir = getAppFilesDir() + "/camera"
            try { FileIo.mkdir(cacheDir) } catch (_e: Exception) {}

            let timestamp = DateTime.now().toUnixTimeStamp().toMilliseconds()
            let cacheName = "camera_${timestamp}.jpg"
            let cachePath = cacheDir + "/" + cacheName

            if (filePath.startsWith("/")) {
                let photoData = readFileBytes(filePath)
                if (photoData.size > 0) {
                    let file = FileIo.open(cachePath, mode: 0o1101)
                    FileIo.write(file.fd, photoData)
                    FileIo.close(file)
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-2: Camera photo cached: ${cachePath} (${photoData.size} bytes)")
                    
                    let photo = SelectedPhoto(uri: "file://" + cachePath, fileName: cacheName, fileSize: Int64(photoData.size))
                    launch { this.sendSelectedPhoto(photo) }
                    return
                }
            }

            let srcFile = FileIo.open(photoUri, mode: 0o0)
            let stat = FileIo.stat(srcFile.fd)
            if (stat.size > 0) {
                let buffer = Array<Byte>(stat.size, repeat: 0)
                let bytesRead = FileIo.read(srcFile.fd, buffer)
                FileIo.close(srcFile)
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-2: Read ${bytesRead} bytes from camera URI")

                let dstFile = FileIo.open(cachePath, mode: 0o1101)
                FileIo.write(dstFile.fd, buffer)
                FileIo.close(dstFile)

                let photo = SelectedPhoto(uri: "file://" + cachePath, fileName: cacheName, fileSize: stat.size)
                launch { this.sendSelectedPhoto(photo) }
            } else {
                FileIo.close(srcFile)
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-2: Camera photo file is empty")
                launch { this.isSendingMedia = false }
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[ChatRoomPage] P6-2: Failed to process camera photo: ${e}")
            launch { this.isSendingMedia = false }
        }
    }

    /**
     * 通过系统浏览器打开 URL
     * 使用 Want(action: viewData, uri: url) 拉起默认浏览器
     */
    private func openWebUrl(url: String): Unit {
        match (getGlobalAbilityContext()) {
            case Some(ctx) =>
                let want = Want(
                    action: "ohos.want.action.viewData",
                    uri: url
                )
                try {
                    ctx.startAbility(want)
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] Opening URL: ${url}")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] openWebUrl failed: ${e}")
                }
            case None =>
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] No context for openWebUrl")
        }
    }

    // ==================== Phase P0-2: 搜索跳转辅助方法 ====================

    /**
     * 根据消息 ID 定位并滚动到目标消息
     * 遍历 viewModel.messageList 找到匹配的 index，调用 listScroller.scrollToIndex
     */
    private func scrollToMessage(msgId: Int64): Unit {
        let messages = this.viewModel.messageList
        var targetIdx: Int64 = -1
        var i: Int64 = 0
        while (i < Int64(messages.size)) {
            if (messages[i].id == msgId) {
                targetIdx = i
                break
            }
            i += 1
        }
        if (targetIdx >= 0) {
            Hilog.info(0, "CjTelegram", "[ChatRoomPage] Scrolling to message idx=${targetIdx}")
            try {
                this.listScroller.scrollToIndex(Int32(targetIdx), smooth: true, align: ScrollAlign.Center)
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] scrollToIndex failed: ${e}")
            }
        } else {
            Hilog.info(0, "CjTelegram", "[ChatRoomPage] Message ${msgId} not found in current list")
        }
    }

    // ==================== Phase P0-1: 转发消息辅助方法 ====================
    
    /**
     * 加载对话列表用于转发选择器
     * 优先复用 ChatListViewModel 缓存，无缓存时调 RealChatListService.getDialogs()
     */
    private func loadForwardDialogs(): Unit {
        match (getChatListVM()) {
            case Some(vm) =>
                if (vm.chatList.size > 0) {
                    this.forwardDialogs = vm.chatList
                    Hilog.info(0, "CjTelegram", "[ChatRoomPage] Forward dialogs loaded from cache")
                    return
                }
            case None => ()
        }
        // 缓存为空，异步加载
        spawn {
            try {
                let svc = getRealChatListService()
                let dialogs = svc.getDialogs()
                this.forwardDialogs = dialogs
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] Forward dialogs loaded from service")
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[ChatRoomPage] Load forward dialogs failed: ${e}")
            }
        }
    }
    
    /**
     * 获取过滤后的转发目标对话列表（供 build 中 ForEach 使用）
     * 按搜索关键字过滤聊天名称
     */
    private func getFilteredForwardDialogs(): Array<ChatEntry> {
        let result = ArrayList<ChatEntry>()
        let searchLower = this.forwardSearchText.toAsciiLower()
        for (chat in this.forwardDialogs) {
            if (searchLower.size == 0 || chat.name.toAsciiLower().contains(searchLower)) {
                result.add(ChatEntry(chat))
            }
        }
        return result.toArray()
    }
    
    /**
     * 执行转发：关闭选择器 → 调用 ViewModel.forwardMessage → 真实 API 调用
     * 
     * 数据流: onClick → executeForward → ChatRoomViewModel.forwardMessage
     *   → RealMessageService.forwardMessages → messages.forwardMessages TL
     */
    private func executeForward(targetChat: Chat): Unit {
        let targetId = targetChat.id
        let targetPeerType = targetChat.peerType
        let targetName = targetChat.name
        
        // 关闭选择器
        this.showForwardPicker = false
        this.forwardSearchText = ""
        
        Hilog.info(0, "CjTelegram", "[ChatRoomPage] Forwarding msg ${this.forwardMsgId} to ${targetName} (${targetPeerType}:${targetId})")
        
        // 调用 ViewModel 执行真实转发（内部会暂停 polling + 调用 MTProto API）
        this.viewModel.forwardMessage(this.forwardMsgId, targetPeerType, targetId)
    }
}

// ==================== 辅助函数 ====================

/**
 * 扫描目录查找照片文件
 */
func scanPhotoDirectory(dirPath: String): ArrayList<String> {
    let results = ArrayList<String>()
    try {
        let dirExists = FileIo.access(dirPath)
        if (!dirExists) { return results }
        
        let entries = FileIo.listFile(dirPath)
        for (entry in entries) {
            let filePath = dirPath + "/" + entry
            results.add(filePath)
            Hilog.info(0, "CjTelegram", "[scanPhotoDir] Found: ${filePath}")
        }
    } catch (e: Exception) {
        Hilog.info(0, "CjTelegram", "[scanPhotoDir] Error scanning: ${e}")
    }
    return results
}

// ==================== Phase P6-3: 消息分组位置计算 ====================

/**
 * 计算消息列表中每条消息的分组位置
 * 
 * 分组规则：
 * - 相邻消息 senderId 相同
 * - 方向相同（都是 isSent 或都不是）
 * - 时间间隔不超过 180 秒
 * - 不被 service 消息打断
 * 
 * 计算结果直接写入 Message 字段：
 * - isFirstInGroup, isLastInGroup, isMiddleInGroup, isSingleMessage
 * - showDateSeparator, dateSeparatorText
 */
func computeMessageGroupPositions(messages: ArrayList<Message>): Unit {
    let count = messages.size
    if (count == 0) { return }
    
    for (i in 0..count) {
        let msg = messages[i]
        
        // 默认值
        msg.isFirstInGroup = true
        msg.isLastInGroup = true
        msg.isMiddleInGroup = false
        msg.isSingleMessage = true
        msg.showDateSeparator = false
        msg.dateSeparatorText = ""
        
        // 日期分隔线检查（与前一条消息比较）
        if (i > 0) {
            let prev = messages[i - 1]
            if (prev.rawTimestamp > 0 && msg.rawTimestamp > 0) {
                let prevDay = prev.rawTimestamp / 86400
                let curDay = msg.rawTimestamp / 86400
                if (prevDay != curDay) {
                    msg.showDateSeparator = true
                    msg.dateSeparatorText = formatDateSeparator(msg.rawTimestamp)
                }
            }
        } else if (msg.rawTimestamp > 0) {
            // 第一条消息也显示日期
            msg.showDateSeparator = true
            msg.dateSeparatorText = formatDateSeparator(msg.rawTimestamp)
        }
        
        // 分组：检查与前一条是否同组
        var sameGroupWithPrev = false
        if (i > 0) {
            let prev = messages[i - 1]
            sameGroupWithPrev = canGroupMessages(prev, msg)
        }
        
        // 分组：检查与后一条是否同组
        var sameGroupWithNext = false
        if (i < count - 1) {
            let next = messages[i + 1]
            sameGroupWithNext = canGroupMessages(msg, next)
        }
        
        // 日期分隔线打断分组
        if (msg.showDateSeparator) {
            sameGroupWithPrev = false
        }
        // 下一条如果有日期分隔线也打断
        if (i < count - 1 && messages[i + 1].showDateSeparator) {
            // 需要再检查下一条的日期分隔（还未计算，手动检查）
            let next = messages[i + 1]
            if (next.rawTimestamp > 0 && msg.rawTimestamp > 0) {
                let curDay = msg.rawTimestamp / 86400
                let nextDay = next.rawTimestamp / 86400
                if (curDay != nextDay) {
                    sameGroupWithNext = false
                }
            }
        }
        
        if (sameGroupWithPrev && sameGroupWithNext) {
            msg.isFirstInGroup = false
            msg.isLastInGroup = false
            msg.isMiddleInGroup = true
            msg.isSingleMessage = false
        } else if (sameGroupWithPrev && !sameGroupWithNext) {
            msg.isFirstInGroup = false
            msg.isLastInGroup = true
            msg.isMiddleInGroup = false
            msg.isSingleMessage = false
        } else if (!sameGroupWithPrev && sameGroupWithNext) {
            msg.isFirstInGroup = true
            msg.isLastInGroup = false
            msg.isMiddleInGroup = false
            msg.isSingleMessage = false
        } else {
            msg.isFirstInGroup = true
            msg.isLastInGroup = true
            msg.isMiddleInGroup = false
            msg.isSingleMessage = true
        }
    }
}

/**
 * 判断两条消息是否可以分为同一组
 * 条件：同 sender、同方向、间隔不超 180 秒、无 service 消息
 */
func canGroupMessages(prev: Message, curr: Message): Bool {
    // service 消息打断分组
    if (prev.messageType == "service" || curr.messageType == "service") {
        return false
    }
    // 通话消息打断分组
    if (prev.isCallMessage || curr.isCallMessage) {
        return false
    }
    // 方向不同
    if (prev.isSent != curr.isSent) {
        return false
    }
    // 发送者不同
    if (prev.senderId != curr.senderId) {
        return false
    }
    // 时间间隔超过 180 秒
    if (prev.rawTimestamp > 0 && curr.rawTimestamp > 0) {
        let gap = curr.rawTimestamp - prev.rawTimestamp
        if (gap > 180 || gap < -180) {
            return false
        }
    }
    return true
}

/**
 * 格式化日期分隔线文字
 * 将 UNIX 时间戳转为 "Today"、"Yesterday"、"Feb 15" 等
 */
func formatDateSeparator(timestamp: Int64): String {
    // 使用简单日期判断（UTC 近似）
    let now = DateTime.now()
    let nowTs = now.toUnixTimeStamp().toSeconds()
    let todayStart = (nowTs / 86400) * 86400
    let msgDay = timestamp / 86400
    let todayDay = nowTs / 86400
    
    if (msgDay == todayDay) {
        return "Today"
    } else if (msgDay == todayDay - 1) {
        return "Yesterday"
    } else {
        // 将时间戳转为月+日格式
        let dt = DateTime.fromUnixTimeStamp(Duration.second * timestamp)
        let monthVal = dt.monthValue
        let day = dt.dayOfMonth
        let monthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        if (monthVal >= 1 && monthVal <= 12) {
            return "${monthNames[monthVal - 1]} ${day}"
        }
        return "${monthVal}/${day}"
    }
}

/**
 * 读取文件为字节数组
 */
func readFileBytes(filePath: String): Array<Byte> {
    try {
        let file = FileIo.open(filePath, mode: 0o0)  // 只读模式
        let stat = FileIo.stat(filePath)
        let fileSize = stat.size
        if (fileSize <= 0) {
            FileIo.close(file)
            return Array<Byte>(0, repeat: 0)
        }
        let buffer = Array<Byte>(fileSize, repeat: 0)
        let bytesRead = FileIo.read(file.fd, buffer)
        FileIo.close(file)
        Hilog.info(0, "CjTelegram", "[readFileBytes] Read ${bytesRead} bytes from ${filePath}")
        return buffer
    } catch (e: Exception) {
        Hilog.info(0, "CjTelegram", "[readFileBytes] Error: ${e}")
        return Array<Byte>(0, repeat: 0)
    }
}
