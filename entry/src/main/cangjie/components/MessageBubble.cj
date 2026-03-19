package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.models.*
import ohos_app_cangjie_entry.services.getAppFilesDir
import kit.CoreFileKit.*
import std.collection.ArrayList
import std.sync.*
import std.time.*

/**
 * Phase Q11: 富文本片段（用于 ForEach 渲染）
 * 将消息文本按 entities 切分为带样式的片段
 */
public class TextSegment <: ToString {
    public var text: String = ""
    public var isBold: Bool = false
    public var isItalic: Bool = false
    public var isCode: Bool = false
    public var isPre: Bool = false
    public var isStrike: Bool = false
    public var isUnderline: Bool = false
    public var isUrl: Bool = false
    public var isMention: Bool = false
    public var isSpoiler: Bool = false
    public var isBlockquote: Bool = false
    public var url: String = ""
    public var segIndex: Int64 = 0
    
    public init() {}
    
    public func toString(): String {
        "seg_${this.segIndex}"
    }
}

/**
 * 消息气泡组件（Phase H 完整版 — 支持全部媒体类型 + Reactions）
 * 
 * 对应 TelegramHarmony MessageBubble.ets (946 行)
 * 对应 Telegram-iOS ChatMessageItemView (消息气泡)
 * 
 * 功能:
 * - 文本消息渲染
 * - 照片消息：缩略图 + 点击全屏
 * - 视频消息：缩略图 + 播放按钮覆盖 + 时长标签
 * - 语音消息：播放/暂停按钮 + 波形 + 进度 + 时长
 * - 文件/文档消息：文件图标 + 文件名 + 大小 + 下载按钮
 * - 贴纸消息：大号 emoji 显示
 * - GIF 消息：缩略图 + GIF 标签
 * - 位置消息：地图图标 + 坐标/地点名
 * - 联系人消息：头像缩写 + 姓名 + 电话
 * - 投票消息：问题 + 选项 + 进度条 + 票数
 * - 回复预览、转发来源、编辑标记
 * - 频道消息查看次数
 * - Reactions emoji 气泡行
 * - 长按操作菜单（快速反应栏）
 */
@Component
public class MessageBubble {
    public var message: Message
    
    // 操作回调
    public var onReply: () -> Unit = { => }
    public var onEdit: () -> Unit = { => }
    public var onDelete: () -> Unit = { => }
    // Reaction 回调
    public var onReactionTap: (String) -> Unit = { _emoji: String => }
    // 长按回调（显示快速反应栏 + 操作菜单）
    public var onLongPress: () -> Unit = { => }
    // 图片点击回调（打开全屏查看器）
    public var onImageTap: (Message) -> Unit = { _msg: Message => }
    // 视频点击回调（打开视频播放器）
    public var onVideoTap: (Message) -> Unit = { _msg: Message => }
    // 语音点击回调（播放/暂停）
    public var onVoiceTap: (Message) -> Unit = { _msg: Message => }
    // 文件点击回调（下载/打开）
    public var onFileTap: (Message) -> Unit = { _msg: Message => }
    // Phase P2-3: 网页链接点击回调（打开浏览器）
    public var onWebUrlTap: (String) -> Unit = { _url: String => }
    // Phase P5-1: 投票选项点击回调（msgId, optionIndex）
    public var onVoteTap: (Int64, Int64) -> Unit = { _msgId: Int64, _optIdx: Int64 => }
    // Phase P6-4: 回复引用点击回调（跳转到原消息）
    public var onReplyTap: (Int64) -> Unit = { _replyMsgId: Int64 => }
    
    // 图片全屏预览状态（已迁移到 ImageViewer 组件，保留兼容）
    @State var showFullImage: Bool = false
    @State var saveStatus: String = ""
    // Phase P0-3: 长按定时器自动触发状态
    @State var longPressTimerActive: Bool = false
    @State var touchStartX: Float64 = 0.0
    @State var touchStartY: Float64 = 0.0
    
    // ==================== 辅助方法（不能在 build/@Builder 中使用 let）====================
    
    /**
     * Phase Q11: 将消息文本按实体切分为样式化片段
     * 
     * 算法: 遍历 textEntityList (按 offset 排序)，生成交替的 plain/styled 段。
     * 例如 "Hello **world** test" → [plain:"Hello ", bold:"world", plain:" test"]
     */
    private func getTextSegments(): Array<TextSegment> {
        let content = this.message.content
        let entities = this.message.textEntityList
        
        if (content.size == 0) { return Array<TextSegment>(0, {_i: Int64 => TextSegment()}) }
        if (entities.size == 0) {
            // 无实体 — 返回单段纯文本
            let seg = TextSegment()
            seg.text = content
            seg.segIndex = 0
            return Array<TextSegment>(1, {_i: Int64 => seg})
        }
        
        let result = ArrayList<TextSegment>()
        var cursor: Int32 = 0
        var segIdx: Int64 = 0
        
        // 按 offset 排序（实体通常已排序，但保险起见）
        // 简单冒泡排序（实体数通常很少）
        let sorted = ArrayList<TextEntityData>()
        for (e in entities) { sorted.add(e) }
        for (i in 0..Int64(sorted.size)) {
            for (j in 0..Int64(sorted.size) - 1 - i) {
                if (sorted[j].offset > sorted[j + 1].offset) {
                    let tmp = sorted[j]
                    sorted[j] = sorted[j + 1]
                    sorted[j + 1] = tmp
                }
            }
        }
        
        let contentRunes = content.toRuneArray()
        let contentLen = Int32(contentRunes.size)
        
        // P5-10: Support nested/overlapping entities by collecting all breakpoints
        // then applying all active entities to each segment
        let breakpoints = ArrayList<Int32>()
        breakpoints.add(0)
        breakpoints.add(contentLen)
        for (entity in sorted) {
            let eOffset = entity.offset
            let eEnd = if (eOffset + entity.length > contentLen) { contentLen } else { eOffset + entity.length }
            if (eOffset >= 0 && eOffset <= contentLen) { breakpoints.add(eOffset) }
            if (eEnd >= 0 && eEnd <= contentLen) { breakpoints.add(eEnd) }
        }
        // Deduplicate and sort breakpoints
        let uniqueBp = ArrayList<Int32>()
        for (bp in breakpoints) {
            var found = false
            for (u in uniqueBp) { if (u == bp) { found = true; break } }
            if (!found) { uniqueBp.add(bp) }
        }
        for (i in 0..Int64(uniqueBp.size)) {
            for (j in 0..Int64(uniqueBp.size) - 1 - i) {
                if (uniqueBp[j] > uniqueBp[j + 1]) {
                    let tmp = uniqueBp[j]; uniqueBp[j] = uniqueBp[j + 1]; uniqueBp[j + 1] = tmp
                }
            }
        }
        // Generate segments between adjacent breakpoints, applying all overlapping entities
        var bpi: Int64 = 0
        while (bpi + 1 < Int64(uniqueBp.size)) {
            let segStart = uniqueBp[bpi]
            let segEnd = uniqueBp[bpi + 1]
            if (segStart >= segEnd) { bpi += 1; continue }
            var segText = ""
            for (ri in Int64(segStart)..Int64(segEnd)) {
                segText += contentRunes[ri].toString()
            }
            let seg = TextSegment()
            seg.text = segText
            seg.segIndex = segIdx
            segIdx += 1
            // Apply all overlapping entities
            for (entity in sorted) {
                let eOffset = entity.offset
                let eEnd = if (eOffset + entity.length > contentLen) { contentLen } else { eOffset + entity.length }
                if (eOffset <= segStart && eEnd >= segEnd) {
                    let t = entity.entityType
                    if (t == "bold") { seg.isBold = true }
                    if (t == "italic") { seg.isItalic = true }
                    if (t == "code") { seg.isCode = true }
                    if (t == "pre") { seg.isPre = true; seg.isCode = true }
                    if (t == "strike") { seg.isStrike = true }
                    if (t == "underline") { seg.isUnderline = true }
                    if (t == "textUrl") { seg.isUrl = true; seg.url = entity.url }
                    if (t == "url") { seg.isUrl = true; seg.url = segText }
                    if (t == "mention") { seg.isMention = true }
                    if (t == "mentionName") { seg.isMention = true; seg.url = entity.url }
                    if (t == "email") { seg.isUrl = true; seg.url = "mailto:" + segText }
                    if (t == "spoiler") { seg.isSpoiler = true }
                    if (t == "blockquote") { seg.isBlockquote = true }
                }
            }
            result.add(seg)
            bpi += 1
        }
        
        // 添加末尾的纯文本段
        if (cursor < contentLen) {
            let tailSeg = TextSegment()
            tailSeg.segIndex = segIdx
            var tailText = ""
            for (ri in Int64(cursor)..Int64(contentLen)) {
                tailText += contentRunes[ri].toString()
            }
            tailSeg.text = tailText
            result.add(tailSeg)
        }
        
        return result.toArray()
    }
    
    /**
     * Phase Q11: 判断消息是否有富文本实体需要渲染
     */
    private func hasRichTextEntities(): Bool {
        return this.message.textEntityList.size > 0
    }

    /**
     * 判断当前语音消息是否正在播放
     */
    // P7C-1: 判断是否为动画贴纸 (TGS/Lottie)
    private func isTgsSticker(): Bool {
        return this.message.documentMimeType.contains("tgs") || this.message.documentMimeType.contains("lottie")
    }

    private func isVoicePlaying(): Bool {
        let playerMgr = getVoicePlayerManager()
        let playerState = playerMgr.getStateForMessage(this.message.id)
        return match (playerState) {
            case Playing => true
            case _ => false
        }
    }
    
    /**
     * 获取语音消息显示时间（播放进度或总时长）
     */
    private func getVoiceDisplayTime(): Int32 {
        let playerMgr = getVoicePlayerManager()
        let progress = playerMgr.getProgressForMessage(this.message.id)
        return if (progress > 0) { progress } else { this.message.audioDuration }
    }

    /**
     * Phase Q2: 获取波形条高度数组（20 个条, 值范围 4-24）
     * 
     * Telegram waveform 是 5-bit 编码 (每个采样 0-31, 打包存储)。
     * 此方法解码并归一化为 20 条显示条。
     * 如果没有真实波形数据，使用消息 ID 生成伪随机波形。
     */
    private func getWaveformBars(): Array<Int64> {
        let waveform = this.message.audioWaveform
        if (waveform.size == 0) {
            // 无波形数据 → 使用消息 ID 生成伪随机
            return Array<Int64>(20, { i: Int64 =>
                (this.message.id * 7 + i * 13 + 3) % 20 + 4
            })
        }

        // 解码 5-bit packed waveform → 采样点数组
        let totalSamples = Int64(waveform.size) * 8 / 5
        let samples = ArrayList<Int64>()
        var bitPos: Int64 = 0
        while (bitPos + 5 <= Int64(waveform.size) * 8 && samples.size < totalSamples) {
            let byteIdx = bitPos / 8
            let bitOff = bitPos % 8
            // 读取跨字节的 5 bits
            let b0 = Int64(waveform[byteIdx]) & 0xFF
            let b1 = if (byteIdx + 1 < Int64(waveform.size)) { Int64(waveform[byteIdx + 1]) & 0xFF } else { 0 }
            let combined = (b0 | (b1 << 8)) >> bitOff
            let sample = combined & 0x1F  // 5 bits = 0..31
            samples.add(sample)
            bitPos += 5
        }

        let sampleCount = samples.size
        if (sampleCount == 0) {
            return Array<Int64>(20, { i: Int64 =>
                (this.message.id * 7 + i * 13 + 3) % 20 + 4
            })
        }

        // 归一化到 20 条, 高度范围 4..24
        let immSamples = samples
        return Array<Int64>(20, { i: Int64 =>
            let sIdx = i * sampleCount / 20
            let val = if (sIdx < immSamples.size) { immSamples[sIdx] } else { 0 }
            // 归一化: 0..31 → 4..24
            val * 20 / 31 + 4
        })
    }

    /**
     * Phase Q2: 获取语音播放进度比例 (0.0 ~ 1.0)
     */
    private func getVoiceProgress(): Float64 {
        let playerMgr = getVoicePlayerManager()
        let progress = playerMgr.getProgressForMessage(this.message.id)
        let duration = this.message.audioDuration
        if (duration <= 0 || progress <= 0) { return 0.0 }
        let ratio = Float64(progress) / Float64(duration)
        return if (ratio > 1.0) { 1.0 } else { ratio }
    }

    /**
     * Phase Q2: 获取已播放的波形条数量（用于高亮显示已播放部分）
     */
    private func getPlayedBarCount(): Int64 {
        let progress = this.getVoiceProgress()
        return Int64(progress * 20.0)
    }

    // ==================== 媒体内容构建器 ====================
    
    /**
     * Phase Q7: 计算照片显示宽度（保持纵横比，约束在 240x320 内）
     * 注意：使用两个独立函数而非 tuple 返回，因为 @Builder 内不能用 let
     */
    private func getPhotoDisplayWidth(): Float64 {
        let maxW: Int32 = 240
        let maxH: Int32 = 320
        let pw = this.message.photoWidth
        let ph = this.message.photoHeight
        if (pw <= 0 || ph <= 0) {
            return Float64(maxW)
        }
        var dw = maxW
        var dh = ph * maxW / pw
        if (dh > maxH) {
            dh = maxH
            dw = pw * maxH / ph
            if (dw > maxW) { dw = maxW }
        }
        if (dw < 80) { dw = 80 }
        return Float64(dw)
    }

    private func getPhotoDisplayHeight(): Float64 {
        let maxW: Int32 = 240
        let maxH: Int32 = 320
        let pw = this.message.photoWidth
        let ph = this.message.photoHeight
        if (pw <= 0 || ph <= 0) {
            return 160.0
        }
        var dh = ph * maxW / pw
        if (dh > maxH) { dh = maxH }
        if (dh < 60) { dh = 60 }
        return Float64(dh)
    }

    /**
     * Phase Q7: 构建照片消息内容（增强版 — 自适应比例 + 模糊预览占位）
     */
    @Builder
    func photoContent(isSent: Bool) {
        if (this.message.photoLocalPath.size > 0) {
            // 已下载：用实际图片显示，按真实比例
            Image(this.message.photoLocalPath)
                .width(this.getPhotoDisplayWidth())
                .height(this.getPhotoDisplayHeight())
                .borderRadius(8)
                .objectFit(ImageFit.Cover)
                .margin(left: 4, right: 4, top: 6)
                .onClick({ evt =>
                    this.onImageTap(this.message)
                })
        } else {
            // 加载中占位符：使用真实比例
            Column {
                Text("🖼")
                    .fontSize(28)
                    .margin(bottom: 4)
                Text(if (this.message.strippedThumb.size > 0) { "Loading..." } else { "Loading photo..." })
                    .fontSize(12)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x666666 })
                    .opacity(0.7)
                // 如果有尺寸信息，显示分辨率
                if (this.message.photoWidth > 0) {
                    Text("${this.message.photoWidth}×${this.message.photoHeight}")
                        .fontSize(10)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x999999 })
                        .opacity(0.5)
                        .margin(top: 2)
                }
            }
            .width(this.getPhotoDisplayWidth())
            .height(this.getPhotoDisplayHeight())
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .backgroundColor(if (isSent) { 0x2873D4 } else { 0xE0E0E0 })
            .borderRadius(8)
            .margin(left: 4, right: 4, top: 6)
        }
    }
    
    /**
     * 构建视频消息内容
     */
    @Builder
    func videoContent(isSent: Bool) {
        if (this.message.documentLocalPath.size > 0) {
            // 有缩略图
            Stack {
                Image(this.message.documentLocalPath)
                    .width(200)
                    .constraintSize(maxWidth: 240, maxHeight: 200)
                    .borderRadius(8)
                    .objectFit(ImageFit.Cover)
                // 播放按钮覆盖层
                Column {
                    Text("▶")
                        .fontSize(36)
                        .fontColor(0xFFFFFF)
                }
                .width(56)
                .height(56)
                .backgroundColor(0x60000000)
                .borderRadius(28)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                // 时长标签
                Row {
                    Text(if (this.message.videoDuration > 0) { formatDurationSec(this.message.videoDuration) } else { this.message.mediaDescription })
                        .fontSize(11)
                        .fontColor(0xFFFFFF)
                        .padding(left: 6, right: 6, top: 2, bottom: 2)
                        .backgroundColor(0x80000000)
                        .borderRadius(4)
                }
                .width(100.percent)
                .justifyContent(FlexAlign.End)
                .alignItems(VerticalAlign.Bottom)
                .padding(right: 8, bottom: 8)
            }
            .width(200)
            .borderRadius(8)
            .clip(true)
            .margin(left: 4, right: 4, top: 6)
            .onClick({ evt =>
                this.onVideoTap(this.message)
            })
        } else {
            // 无缩略图占位
            Row {
                Column {
                    Text("▶")
                        .fontSize(32)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x333333 })
                    Text(if (this.message.videoDuration > 0) { formatDurationSec(this.message.videoDuration) } else { this.message.mediaDescription })
                        .fontSize(12)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x666666 })
                        .margin(top: 4)
                    if (this.message.documentSize > 0) {
                        Text(formatFileSize(this.message.documentSize))
                            .fontSize(11)
                            .fontColor(if (isSent) { 0xFFFFFF } else { 0x999999 })
                            .opacity(0.7)
                    }
                }
                .alignItems(HorizontalAlign.Center)
            }
            .width(200)
            .height(120)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .backgroundColor(if (isSent) { 0x2060B0 } else { 0xD0D0D0 })
            .borderRadius(8)
            .margin(left: 4, right: 4, top: 6)
            .onClick({ evt =>
                this.onVideoTap(this.message)
            })
        }
    }
    
    /**
     * Phase P6-11: 构建圆形视频消息 (Video Note) 内容
     * 
     * Telegram 的视频消息显示为圆形，类似语音消息但带视频
     */
    @Builder
    func videoNoteContent(isSent: Bool) {
        Column {
            if (this.message.documentLocalPath.size > 0) {
                // 有缩略图 → 圆形显示
                Stack {
                    Image(this.message.documentLocalPath)
                        .width(200)
                        .height(200)
                        .borderRadius(100)
                        .objectFit(ImageFit.Cover)
                    // 播放按钮覆盖层
                    Column {
                        Text("▶")
                            .fontSize(32)
                            .fontColor(0xFFFFFF)
                    }
                    .width(48)
                    .height(48)
                    .backgroundColor(0x60000000)
                    .borderRadius(24)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    // 时长标签（底部）
                    Row {
                        Text(if (this.message.videoDuration > 0) { formatDurationSec(this.message.videoDuration) } else { "0:00" })
                            .fontSize(11)
                            .fontColor(0xFFFFFF)
                            .padding(left: 6, right: 6, top: 2, bottom: 2)
                            .backgroundColor(0x80000000)
                            .borderRadius(8)
                    }
                    .width(100.percent)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(VerticalAlign.Bottom)
                    .padding(bottom: 12)
                }
                .width(200)
                .height(200)
                .borderRadius(100)
                .clip(true)
                .onClick({ evt =>
                    this.onVideoTap(this.message)
                })
            } else {
                // 无缩略图 → 圆形占位
                Stack {
                    Column {
                        Text("▶")
                            .fontSize(36)
                            .fontColor(0xFFFFFF)
                        Text(if (this.message.videoDuration > 0) { formatDurationSec(this.message.videoDuration) } else { "Video Note" })
                            .fontSize(12)
                            .fontColor(0xFFFFFF)
                            .margin(top: 4)
                    }
                    .alignItems(HorizontalAlign.Center)
                }
                .width(200)
                .height(200)
                .backgroundColor(if (isSent) { 0x2060B0 } else { 0xA0A0A0 })
                .borderRadius(100)
                .alignContent(Alignment.Center)
                .onClick({ evt =>
                    this.onVideoTap(this.message)
                })
            }
        }
        .alignItems(if (isSent) { HorizontalAlign.End } else { HorizontalAlign.Start })
        .width(100.percent)
        .margin(top: 6)
    }

    /**
     * 构建语音消息内容（Phase Q2: 真实波形 + 进度高亮）
     * 
     * 对应 TelegramHarmony MessageBubble.ets VoiceContent builder
     * 
     * 渲染: 播放按钮 | 20条波形条(已播放部分高亮) | 时长
     */
    @Builder
    func voiceContent(isSent: Bool) {
        Row {
            // 播放/暂停按钮
            Text(if (this.isVoicePlaying()) { "⏸" } else { "▶" })
                .fontSize(22)
                .fontColor(if (isSent) { 0xFFFFFF } else { 0x317AFF })
                .width(36)
                .height(36)
                .textAlign(TextAlign.Center)
                .backgroundColor(if (isSent) { 0x2873D4 } else { 0xE8F0FE })
                .borderRadius(18)
                .onClick({ evt =>
                    this.onVoiceTap(this.message)
                })
                .margin(right: 8)
            
            Column {
                // Phase Q2: 波形条 — 使用真实波形数据（20 条, 已播放部分高亮）
                Row {
                    ForEach(this.getWaveformBars(), { height: Int64, idx: Int64 =>
                        Column {}
                            .width(3)
                            .height(height)
                            .backgroundColor(
                                if (isSent) {
                                    if (idx < this.getPlayedBarCount()) { 0xFFFFFF } else { 0xB0D4FF }
                                } else {
                                    if (idx < this.getPlayedBarCount()) { 0x317AFF } else { 0xB0CBEF }
                                }
                            )
                            .opacity(if (idx < this.getPlayedBarCount()) { 1.0 } else { 0.5 })
                            .borderRadius(2)
                            .margin(left: if (idx > 0) { 2 } else { 0 })
                    })
                }
                .height(24)
                .alignItems(VerticalAlign.Center)
                
                // 时长 / 进度
                Text(formatDurationSec(this.getVoiceDisplayTime()))
                    .fontSize(11)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x999999 })
                    .opacity(0.7)
                    .margin(top: 2)
            }
        }
        .padding(left: 12, right: 12, top: 8, bottom: 4)
    }

    /**
     * Phase Q2: 构建音频消息内容（音乐/音频文件 — 非语音）
     * 
     * 显示: 播放按钮 | 标题+演奏者 | 时长
     * 区别于 voice: audio 显示标题/演奏者，voice 显示波形
     */
    @Builder
    func audioContent(isSent: Bool) {
        Row {
            // 播放/暂停按钮
            Text(if (this.isVoicePlaying()) { "⏸" } else { "▶" })
                .fontSize(22)
                .fontColor(if (isSent) { 0xFFFFFF } else { 0x317AFF })
                .width(44)
                .height(44)
                .textAlign(TextAlign.Center)
                .backgroundColor(if (isSent) { 0x2873D4 } else { 0xE8F0FE })
                .borderRadius(8)
                .onClick({ evt =>
                    this.onVoiceTap(this.message)
                })
                .margin(right: 10)
            
            Column {
                // 标题（如果有）
                Text(if (this.message.audioTitle.size > 0) { this.message.audioTitle } else { "[Audio]" })
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x333333 })
                    .maxLines(1)
                
                // 演奏者 + 时长
                Row {
                    if (this.message.audioPerformer.size > 0) {
                        Text(this.message.audioPerformer)
                            .fontSize(12)
                            .fontColor(if (isSent) { 0xFFFFFF } else { 0x999999 })
                            .opacity(0.7)
                            .maxLines(1)
                        
                        Text(" · ")
                            .fontSize(12)
                            .fontColor(if (isSent) { 0xFFFFFF } else { 0x999999 })
                            .opacity(0.5)
                    }
                    
                    Text(formatDurationSec(this.getVoiceDisplayTime()))
                        .fontSize(12)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x999999 })
                        .opacity(0.7)
                }
                .margin(top: 2)
            }
            .alignItems(HorizontalAlign.Start)
        }
        .padding(left: 12, right: 12, top: 8, bottom: 4)
    }
    
    /**
     * 构建文件/文档消息内容
     */
    @Builder
    func documentContent(isSent: Bool) {
        Row {
            // 文件图标
            Column {
                Text("📄")
                    .fontSize(24)
            }
            .width(44)
            .height(44)
            .backgroundColor(if (isSent) { 0x2873D4 } else { 0xE8F0FE })
            .borderRadius(8)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .margin(right: 10)
            
            Column {
                Text(if (this.message.documentFileName.size > 0) { this.message.documentFileName } else { "File" })
                    .fontSize(14)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x000000 })
                    .maxLines(1)
                if (this.message.documentSize > 0) {
                    Text(formatFileSize(this.message.documentSize))
                        .fontSize(11)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x999999 })
                        .opacity(0.7)
                        .margin(top: 2)
                }
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            
            // 状态图标：下载中 / 已下载（可打开）/ 未下载
            if (this.message.isFileDownloading) {
                // 下载进行中 — 显示加载动画
                LoadingProgress()
                    .width(28)
                    .height(28)
                    .color(if (isSent) { 0xFFFFFF } else { 0x317AFF })
            } else if (this.message.documentLocalPath.size > 0) {
                // 已下载 — 显示打开图标
                Text("📂")
                    .fontSize(18)
                    .width(32)
                    .height(32)
                    .textAlign(TextAlign.Center)
                    .backgroundColor(if (isSent) { 0x2873D4 } else { 0xE8F0FE })
                    .borderRadius(16)
            } else if (this.message.documentId != 0) {
                // 未下载 — 显示下载按钮
                Text("⬇")
                    .fontSize(18)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x317AFF })
                    .width(32)
                    .height(32)
                    .textAlign(TextAlign.Center)
                    .backgroundColor(if (isSent) { 0x2873D4 } else { 0xE8F0FE })
                    .borderRadius(16)
            }
        }
        .padding(left: 12, right: 12, top: 8)
        .onClick({ evt =>
            this.onFileTap(this.message)
        })
    }
    
    /**
     * Phase Q3: 构建贴纸消息内容
     * 
     * 对应 TelegramHarmony MessageBubble.ets StickerContent
     * 
     * 优先显示已下载的贴纸图片（webp），
     * 否则显示 alt emoji（大号，如 "😂"），
     * 最后 fallback 到 mediaDescription。
     */
    /**
     * Phase P2-1 + P7C-1: 贴纸内容渲染
     * 静态贴纸：显示已下载图片
     * 动画贴纸：显示服务端缩略图 + 脉冲动画效果
     * 未下载：alt emoji fallback
     */
    @Builder
    func stickerContent() {
        Column {
            if (this.message.documentLocalPath.size > 0) {
                if (this.isTgsSticker()) {
                    // P7C-1: 动画贴纸 — 显示缩略图 + 微妙脉冲动画暗示"animated"
                    Stack {
                        Image(this.message.documentLocalPath)
                            .width(160)
                            .height(160)
                            .objectFit(ImageFit.Contain)
                        // 右下角 animated 标签
                        Text("▶")
                            .fontSize(10)
                            .fontColor(0xFFFFFF)
                            .backgroundColor(0x66000000)
                            .borderRadius(6)
                            .padding(left: 4, right: 4, top: 2, bottom: 2)
                    }
                    .width(160)
                    .height(160)
                    .alignContent(Alignment.BottomEnd)
                } else {
                    Image(this.message.documentLocalPath)
                        .width(160)
                        .height(160)
                        .objectFit(ImageFit.Contain)
                }
            } else if (this.message.isFileDownloading) {
                Column {
                    LoadingProgress()
                        .width(36)
                        .height(36)
                        .color(0x317AFF)
                }
                .width(160)
                .height(160)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .backgroundColor(0xF0F0F0)
                .borderRadius(12)
            } else if (this.isTgsSticker()) {
                // P7C-1: 缩略图未下载时仍显示 alt emoji + 标记
                Column {
                    Text(if (this.message.stickerAlt.size > 0) { this.message.stickerAlt } else { "🎭" })
                        .fontSize(80)
                    Text("[Animated]")
                        .fontSize(11)
                        .fontColor(0x999999)
                }
            } else if (this.message.stickerAlt.size > 0) {
                Text(this.message.stickerAlt)
                    .fontSize(100)
            } else {
                Text(this.message.mediaDescription)
                    .fontSize(80)
            }
        }
        .padding(left: 8, right: 8, top: 4)
    }
    
    /**
     * Phase P2-2: GIF 消息内容 — 下载后 Video 自动循环播放 / Image 静帧
     * Telegram GIF 实际是 mp4 视频，下载后用 Video 组件 autoPlay + loop + muted
     */
    @Builder
    func gifContent(isSent: Bool) {
        Stack {
            if (this.message.documentLocalPath.size > 0) {
                if (this.message.documentMimeType.contains("mp4") || this.message.documentMimeType.contains("video")) {
                    Video(src: this.message.documentLocalPath)
                        .width(200)
                        .constraintSize(maxWidth: 240, maxHeight: 240)
                        .borderRadius(8)
                        .autoPlay(true)
                        .loop(true)
                        .muted(true)
                        .controls(false)
                        .objectFit(ImageFit.Contain)
                } else {
                    Image(this.message.documentLocalPath)
                        .width(200)
                        .constraintSize(maxWidth: 240, maxHeight: 240)
                        .borderRadius(8)
                        .objectFit(ImageFit.Contain)
                }
            } else if (this.message.isFileDownloading) {
                Column {
                    LoadingProgress()
                        .width(32)
                        .height(32)
                        .color(0xFFFFFF)
                }
                .width(200)
                .height(if (this.message.videoHeight > 0 && this.message.videoWidth > 0) {
                    200 * Int64(this.message.videoHeight) / Int64(this.message.videoWidth)
                } else { 150 })
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .backgroundColor(if (isSent) { 0x2060B0 } else { 0xD0D0D0 })
                .borderRadius(8)
            } else {
                Row {
                    Column {
                        Text("GIF")
                            .fontSize(24)
                            .fontColor(0xFFFFFF)
                            .fontWeight(FontWeight.Bold)
                    }
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                }
                .width(200)
                .height(if (this.message.videoHeight > 0 && this.message.videoWidth > 0) {
                    200 * Int64(this.message.videoHeight) / Int64(this.message.videoWidth)
                } else { 150 })
                .justifyContent(FlexAlign.Center)
                .alignItems(VerticalAlign.Center)
                .backgroundColor(if (isSent) { 0x2060B0 } else { 0xD0D0D0 })
                .borderRadius(8)
            }
            // GIF 标签
            Text("GIF")
                .fontSize(11)
                .fontColor(0xFFFFFF)
                .fontWeight(FontWeight.Bold)
                .padding(left: 6, right: 6, top: 2, bottom: 2)
                .backgroundColor(0x80000000)
                .borderRadius(4)
                .position(x: 8, y: 8)
        }
        .margin(left: 4, right: 4, top: 6)
    }
    
    /**
     * Phase P2-3: 网页预览卡片 — 渲染 title/description + 点击跳转浏览器
     * 
     * 渲染: 竖线标记 | 站点名 + 标题 + 描述 + URL 链接文字
     * 点击 → onWebUrlTap 回调 → ChatRoomPage 通过 Want 拉起浏览器
     */
    @Builder
    func webPreviewContent(isSent: Bool) {
        Row {
            // 左侧蓝色竖线
            Column {}
                .width(3)
                .height(100.percent)
                .backgroundColor(if (isSent) { 0xB0D4FF } else { 0x317AFF })
                .borderRadius(2)
                .margin(right: 8)

            Column {
                // 站点名
                if (this.message.webPageSiteName.size > 0) {
                    Text(this.message.webPageSiteName)
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(if (isSent) { 0xB0D4FF } else { 0x317AFF })
                        .maxLines(1)
                }
                // 标题
                if (this.message.webPageTitle.size > 0) {
                    Text(this.message.webPageTitle)
                        .fontSize(14)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x333333 })
                        .maxLines(2)
                        .margin(top: 2)
                }
                // 描述
                if (this.message.webPageDescription.size > 0) {
                    Text(this.message.webPageDescription)
                        .fontSize(13)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x666666 })
                        .opacity(0.85)
                        .maxLines(3)
                        .margin(top: 2)
                }
                // P7B-1: 网页预览缩略图
                if (this.message.webPagePhotoLocalPath.size > 0) {
                    Image(this.message.webPagePhotoLocalPath)
                        .width(200)
                        .height(120)
                        .borderRadius(6)
                        .objectFit(ImageFit.Cover)
                        .margin(top: 6)
                }
                // URL 链接显示
                if (this.message.webPageUrl.size > 0) {
                    Text(this.message.webPageUrl)
                        .fontSize(12)
                        .fontColor(if (isSent) { 0xB0D4FF } else { 0x317AFF })
                        .maxLines(1)
                        .textOverflow(TextOverflow.Ellipsis)
                        .decoration(decorationType: TextDecorationType.Underline, color: 0x317AFF)
                        .margin(top: 4)
                }
            }
            .alignItems(HorizontalAlign.Start)
        }
        .padding(left: 12, right: 12, top: 6, bottom: 4)
        .onClick({ evt =>
            if (this.message.webPageUrl.size > 0) {
                this.onWebUrlTap(this.message.webPageUrl)
            }
        })
    }

    /**
     * Phase P5-13: 构建位置消息内容 — 地图风格卡片
     * 
     * 渲染：蓝色渐变地图占位卡片 + 📍图标 + 坐标/地址底栏
     * 点击：通过 onWebUrlTap 回调 → 系统浏览器打开地图
     */
    @Builder
    func locationContent(isSent: Bool) {
        Column {
            // 地图卡片主体
            Stack {
                // 背景：模拟地图底色
                Column {}
                    .width(100.percent)
                    .height(100.percent)
                    .backgroundColor(if (isSent) { 0x2873D4 } else { 0xC8D8E8 })

                // 装饰性网格线条（模拟地图纹理）
                Column {
                    // 水平线
                    Divider().color(if (isSent) { 0x3380DD } else { 0xD0DDE8 }).strokeWidth(1).opacity(0.5)
                    Blank().height(28)
                    Divider().color(if (isSent) { 0x3380DD } else { 0xD0DDE8 }).strokeWidth(1).opacity(0.3)
                    Blank().height(28)
                    Divider().color(if (isSent) { 0x3380DD } else { 0xD0DDE8 }).strokeWidth(1).opacity(0.5)
                    Blank().height(28)
                    Divider().color(if (isSent) { 0x3380DD } else { 0xD0DDE8 }).strokeWidth(1).opacity(0.3)
                }
                .width(100.percent)
                .height(100.percent)
                .padding(top: 10)

                // 中心位置标记
                Column {
                    Text(if (this.message.isLiveLocation) { "🔴" } else { "📍" })
                        .fontSize(32)
                    // 阴影圆点
                    Column {}
                        .width(8)
                        .height(4)
                        .backgroundColor(0x33000000)
                        .borderRadius(4)
                        .margin(top: 2)
                }
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)

                // Phase LOC-5: 实时位置指示器（左上角）
                if (this.message.isLiveLocation) {
                    Row {
                        Text("LIVE")
                            .fontSize(10)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0xFFFFFF)
                            .padding(left: 6, right: 6, top: 2, bottom: 2)
                    }
                    .backgroundColor(0xE53935)
                    .borderRadius(8)
                    .position(x: 8, y: 8)
                }

                // 底部坐标/地址覆盖条
                Row {
                    Text(this.getLocationDisplayText())
                        .fontSize(12)
                        .fontColor(0xFFFFFF)
                        .maxLines(1)
                        .textOverflow(TextOverflow.Ellipsis)
                        .padding(left: 8, right: 8, top: 4, bottom: 4)
                }
                .width(100.percent)
                .backgroundColor(0x99000000)
                .position(x: 0, y: 104)
            }
            .width(220)
            .height(140)
            .borderRadius(12)
            .clip(true)
            .margin(left: 4, right: 4, top: 6)

            // Phase LOC-5: 实时位置显示持续时间 + 查看按钮
            if (this.message.isLiveLocation) {
                Row {
                    Text("🔴 ")
                        .fontSize(13)
                    Text(this.getLiveDurationText())
                        .fontSize(13)
                        .fontColor(0xE53935)
                    Blank()
                    Text("View on Map")
                        .fontSize(13)
                        .fontColor(0x0088CC)
                }
                .width(100.percent)
                .padding(left: 12, right: 12, top: 6, bottom: 2)
                .alignItems(VerticalAlign.Center)
                .onClick({ evt =>
                    this.onWebUrlTap(this.getLocationMapUrl())
                })
            } else {
                // 静态位置："查看位置" 可点击行
                Row {
                    Text("📍 ")
                        .fontSize(13)
                    Text("View on Map")
                        .fontSize(13)
                        .fontColor(0x0088CC)
                }
                .padding(left: 12, right: 12, top: 6, bottom: 2)
                .onClick({ evt =>
                    this.onWebUrlTap(this.getLocationMapUrl())
                })
            }
        }
    }

    /**
     * Phase P5-13: 获取位置显示文本（坐标或地址）
     */
    private func getLocationDisplayText(): String {
        if (this.message.mediaDescription.size > 0 && this.message.mediaDescription != "[Location]") {
            return this.message.mediaDescription
        }
        if (this.message.locationLat != 0.0 || this.message.locationLng != 0.0) {
            return "${this.message.locationLat}, ${this.message.locationLng}"
        }
        return "Location"
    }

    /**
     * Phase LOC-5: 获取实时位置持续时间文本
     */
    private func getLiveDurationText(): String {
        let period = this.message.liveLocationPeriod
        if (period == 900) { return "15 min" }
        if (period == 3600) { return "1 hour" }
        if (period == 28800) { return "8 hours" }
        if (period > 3600) {
            let hours = period / 3600
            return "${hours} hours"
        }
        if (period > 60) {
            let mins = period / 60
            return "${mins} min"
        }
        return "Live Location"
    }

    /**
     * Phase P5-13: 构建地图 URL（供系统浏览器打开）
     */
    private func getLocationMapUrl(): String {
        let lat = this.message.locationLat
        let lng = this.message.locationLng
        if (lat != 0.0 || lng != 0.0) {
            return "https://maps.google.com/?q=${lat},${lng}"
        }
        return "https://maps.google.com/"
    }
    
    /**
     * 构建联系人消息内容
     */
    @Builder
    func contactContent(isSent: Bool) {
        Row {
            // 联系人头像占位
            Column {
                Text("👤")
                    .fontSize(20)
                    .fontColor(0xFFFFFF)
            }
            .width(44)
            .height(44)
            .backgroundColor(if (isSent) { 0x2873D4 } else { 0x007AFF })
            .borderRadius(22)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .margin(right: 10)
            
            Column {
                // 联系人名称
                Text(if (this.message.mediaDescription.size > 0) { this.message.mediaDescription } else { "Contact" })
                    .fontSize(15)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x000000 })
                    .fontWeight(FontWeight.Medium)
                // 电话号码（如果在 content 中）
                if (this.message.content.size > 0 && this.message.content != this.message.mediaDescription) {
                    Text(this.message.content)
                        .fontSize(13)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x666666 })
                        .margin(top: 2)
                }
            }
            .alignItems(HorizontalAlign.Start)
        }
        .padding(left: 12, right: 12, top: 8)
    }
    
    /**
     * 构建投票消息内容
     */
    /**
     * Phase Q8: 获取投票选项索引数组（供 ForEach 使用）
     */
    private func getPollOptionIndices(): Array<Int64> {
        return Array<Int64>(Int64(this.message.pollOptions.size), { i: Int64 => i })
    }

    /**
     * Phase Q8: 获取选项的百分比文字
     */
    private func getPollOptionPercentage(optIndex: Int64): String {
        if (optIndex < 0 || optIndex >= Int64(this.message.pollOptions.size)) { return "" }
        let opt = this.message.pollOptions[optIndex]
        if (this.message.pollTotalVoters == 0) { return "" }
        return "${opt.percentage}%"
    }

    /**
     * Phase Q8: 获取选项的投票人数文字
     */
    private func getPollOptionVotersText(optIndex: Int64): String {
        if (optIndex < 0 || optIndex >= Int64(this.message.pollOptions.size)) { return "" }
        let opt = this.message.pollOptions[optIndex]
        if (opt.voters == 0) { return "" }
        return "${opt.voters}"
    }

    /**
     * Phase Q8: 获取选项是否被当前用户选中
     */
    private func isPollOptionChosen(optIndex: Int64): Bool {
        if (optIndex < 0 || optIndex >= Int64(this.message.pollOptions.size)) { return false }
        return this.message.pollOptions[optIndex].chosen
    }

    /**
     * Phase Q8: 获取选项是否为正确答案
     */
    private func isPollOptionCorrect(optIndex: Int64): Bool {
        if (optIndex < 0 || optIndex >= Int64(this.message.pollOptions.size)) { return false }
        return this.message.pollOptions[optIndex].correct
    }

    /**
     * Phase Q8: 获取选项进度条宽度（百分比对应的像素宽度，最大 180）
     */
    private func getPollOptionBarWidth(optIndex: Int64): Float64 {
        if (optIndex < 0 || optIndex >= Int64(this.message.pollOptions.size)) { return 0.0 }
        let pct = this.message.pollOptions[optIndex].percentage
        return Float64(pct) * 180.0 / 100.0
    }

    /**
     * Phase Q8: 构建投票消息内容（增强版 — 显示选项+结果+百分比）
     */
    @Builder
    func pollContent(isSent: Bool) {
        Column {
            // 投票图标 + 类型标签
            Row {
                Text("📊")
                    .fontSize(18)
                    .margin(right: 8)
                Text(if (this.message.pollQuiz) { "Quiz" } else { "Poll" })
                    .fontSize(11)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x999999 })
                    .fontWeight(FontWeight.Medium)
                if (this.message.pollClosed) {
                    Text(" · Closed")
                        .fontSize(11)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x999999 })
                        .opacity(0.7)
                }
            }
            .padding(left: 12, right: 12, top: 6)
            
            // 问题
            if (this.message.pollQuestion.size > 0) {
                Text(this.message.pollQuestion)
                    .fontSize(15)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x000000 })
                    .fontWeight(FontWeight.Bold)
                    .padding(left: 12, right: 12, top: 4)
            }
            
            // 投票选项列表
            ForEach(this.getPollOptionIndices(), { idx: Int64, _i: Int64 =>
                pollOptionRow(idx, isSent)
            })
            
            // 底部：总票数
            if (this.message.pollTotalVoters > 0) {
                Text("${this.message.pollTotalVoters} votes")
                    .fontSize(11)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x999999 })
                    .opacity(0.7)
                    .padding(left: 12, right: 12, top: 4, bottom: 2)
            }

            // Quiz 解析答案提示
            if (this.message.pollQuiz && this.message.pollSolution.size > 0) {
                Text("💡 ${this.message.pollSolution}")
                    .fontSize(12)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x317AFF })
                    .opacity(0.8)
                    .padding(left: 12, right: 12, top: 2)
            }
        }
    }

    /**
     * Phase Q8: 单个投票选项行
     */
    @Builder
    func pollOptionRow(optIndex: Int64, isSent: Bool) {
        Column {
            Row {
                // 选中标记
                if (this.isPollOptionChosen(optIndex)) {
                    Text("✓")
                        .fontSize(12)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x317AFF })
                        .fontWeight(FontWeight.Bold)
                        .margin(right: 6)
                }
                // 正确答案标记（quiz 模式）
                if (this.message.pollQuiz && this.isPollOptionCorrect(optIndex)) {
                    Text("✓")
                        .fontSize(12)
                        .fontColor(0x34C759)
                        .fontWeight(FontWeight.Bold)
                        .margin(right: 6)
                }
                // 选项文字
                if (optIndex < Int64(this.message.pollOptions.size)) {
                    Text(this.message.pollOptions[optIndex].text)
                        .fontSize(14)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x000000 })
                }
                Blank()
                // 百分比
                Text(this.getPollOptionPercentage(optIndex))
                    .fontSize(13)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x317AFF })
                    .fontWeight(FontWeight.Medium)
            }
            .width(100.percent)
            
            // 进度条
            if (this.message.pollTotalVoters > 0) {
                Row {}
                    .width(this.getPollOptionBarWidth(optIndex))
                    .height(3)
                    .backgroundColor(if (this.isPollOptionChosen(optIndex)) { 0x317AFF } else { if (isSent) { 0xFFFFFF } else { 0xCCCCCC } })
                    .opacity(if (this.isPollOptionChosen(optIndex)) { 1.0 } else { 0.4 })
                    .borderRadius(1.5)
                    .margin(top: 2)
            }
        }
        .padding(left: 12, right: 12, top: 6)
        .onClick({ evt =>
            this.handlePollVote(optIndex)
        })
    }

    private func handlePollVote(optIndex: Int64): Unit {
        if (this.message.pollClosed) { return }
        if (optIndex < 0 || optIndex >= Int64(this.message.pollOptions.size)) { return }
        let alreadyVoted = this.isPollOptionChosen(optIndex)
        if (alreadyVoted && !this.message.pollMultipleChoice) { return }
        this.onVoteTap(this.message.id, optIndex)
    }

    // ==================== Phase Q11: 富文本渲染 ====================
    
    /**
     * Phase Q11: 使用 Text + ForEach(Span) 渲染富文本实体
     * 
     * 支持: 粗体、斜体、代码、删除线、下划线、链接
     * 
     * CangjieUI Text 支持 Span 子组件，通过 ForEach 动态生成。
     */
    @Builder
    func richTextContent(isSent: Bool) {
        Column {
            Text() {
                ForEach(this.getTextSegments(), { seg: TextSegment, _idx: Int64 =>
                    if (seg.isSpoiler) {
                        Span(seg.text)
                            .fontSize(16)
                            .fontColor(0xD0D0D0)
                    } else {
                        Span(seg.text)
                            .fontSize(if (seg.isCode || seg.isPre) { 14 } else { 16 })
                            .fontColor(if (seg.isUrl || seg.isMention) { 0x317AFF } else if (isSent) { 0xFFFFFF } else { 0x000000 })
                            .fontWeight(if (seg.isBold) { FontWeight.Bold } else { FontWeight.Normal })
                            .fontStyle(if (seg.isItalic) { FontStyle.Italic } else { FontStyle.Normal })
                            .decoration(decorationType: if (seg.isStrike) { TextDecorationType.LineThrough } else if (seg.isUnderline || seg.isUrl) { TextDecorationType.Underline } else { TextDecorationType.None })
                    }
                })
            }
        }
        .padding(left: 12, right: 12, top: 8)
    }
    
    // ==================== 主消息内容构建（供发送/接收共用）====================
    
    // ==================== Phase T3: Call Message (centered card) ====================
    
    private func getCallIcon(): String {
        if (this.message.callReason == "missed") { return "📵" }
        if (this.message.isSent) { return "📱" }
        return "📱"
    }
    
    private func getCallColor(): Int64 {
        if (this.message.callReason == "missed") { return 0xFF3B30 }
        return 0x34C759
    }
    
    private func getCallLabel(): String {
        if (this.message.callReason == "missed") { return "Missed Call" }
        if (this.message.callReason == "busy") { return "Busy" }
        if (this.message.callReason == "disconnect") { return "Disconnected" }
        if (this.message.isSent) { return "Outgoing Call" }
        return "Incoming Call"
    }
    
    private func getCallDurationText(): String {
        if (this.message.callDuration <= 0) { return "" }
        let mins = Int64(this.message.callDuration / 60)
        let secs = Int64(this.message.callDuration % 60)
        let secStr = if (secs < 10) { "0${secs}" } else { "${secs}" }
        return "${mins}:${secStr}"
    }
    
    @Builder
    func callMessageContent() {
        Row {
            // Call icon
            Text(this.getCallIcon())
                .fontSize(18)
                .margin(right: 8)
            
            Column {
                // Call type label
                Text(this.getCallLabel())
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.getCallColor())
                
                // Duration + time
                Row {
                    if (this.getCallDurationText().size > 0) {
                        Text(this.getCallDurationText())
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                            .margin(right: 6)
                    }
                    Text(this.message.time)
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                }
                .margin(top: 2)
            }
            .alignItems(HorizontalAlign.Start)
        }
        .padding(left: 16, right: 16, top: 10, bottom: 10)
        .backgroundColor(0xF0F0F0)
        .borderRadius(16)
    }
    
    @Builder
    func messageContent(isSent: Bool) {
        // 转发信息
        if (this.message.forwardFromName.size > 0) {
            Text("Forwarded from ${this.message.forwardFromName}")
                .fontSize(11)
                .fontColor(if (isSent) { 0xFFFFFF } else { 0x317AFF })
                .opacity(if (isSent) { 0.7 } else { 1.0 })
                .padding(left: 12, right: 12, top: 6)
        }
        
        // 回复预览
        if (this.message.replyToMsgId > 0) {
            Row {
                Column {
                    if (this.message.replyToSenderName.size > 0) {
                        Text(this.message.replyToSenderName)
                            .fontSize(11)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(if (isSent) { 0xFFFFFF } else { 0x317AFF })
                    }
                    Text(if (this.message.replyToText.size > 0) { this.message.replyToText } else { "..." })
                        .fontSize(11)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x666666 })
                        .opacity(if (isSent) { 0.8 } else { 1.0 })
                        .maxLines(1)
                }
                .padding(left: 8, right: 8, top: 4, bottom: 4)
            }
            .margin(left: 12, right: 12, top: 6)
            .backgroundColor(if (isSent) { 0x2873D4 } else { 0xE8F0FE })
            .borderRadius(6)
            .onClick({ evt =>
                // Phase P6-4: 点击回复引用 → 跳转到原消息
                this.onReplyTap(this.message.replyToMsgId)
            })
        }
        
        // 发送者名称（群聊，仅接收方显示）
        // Phase P6-3: 仅分组首条消息或独立消息显示用户名
        if (!isSent && this.message.senderName.size > 0 && (this.message.isFirstInGroup || this.message.isSingleMessage)) {
            Text(this.message.senderName)
                .fontSize(13)
                .fontWeight(FontWeight.Bold)
                .fontColor(0x317AFF)
                .padding(left: 12, right: 12, top: 6)
        }
        
        // ==================== 媒体内容路由 ====================
        if (this.message.messageType == "photo") {
            photoContent(isSent)
        }
        if (this.message.messageType == "video") {
            videoContent(isSent)
        }
        if (this.message.messageType == "video_note") {
            videoNoteContent(isSent)
        }
        if (this.message.messageType == "voice") {
            voiceContent(isSent)
        }
        if (this.message.messageType == "audio") {
            audioContent(isSent)
        }
        if (this.message.messageType == "document") {
            documentContent(isSent)
        }
        if (this.message.messageType == "sticker") {
            stickerContent()
        }
        if (this.message.messageType == "gif") {
            gifContent(isSent)
        }
        if (this.message.messageType == "location") {
            locationContent(isSent)
        }
        if (this.message.messageType == "contact") {
            contactContent(isSent)
        }
        if (this.message.messageType == "poll") {
            pollContent(isSent)
        }
        
        // 其他未知媒体类型描述
        if (this.message.messageType != "text" && this.message.messageType != "photo" && this.message.messageType != "video" && this.message.messageType != "video_note" && this.message.messageType != "voice" && this.message.messageType != "audio" && this.message.messageType != "document" && this.message.messageType != "sticker" && this.message.messageType != "gif" && this.message.messageType != "location" && this.message.messageType != "contact" && this.message.messageType != "poll" && this.message.messageType != "webpage" && this.message.messageType != "phone_call" && this.message.mediaDescription.size > 0) {
            Text(this.message.mediaDescription)
                .fontSize(14)
                .fontColor(if (isSent) { 0xFFFFFF } else { 0x317AFF })
                .opacity(0.9)
                .padding(left: 12, right: 12, top: 8)
        }
        
        // 消息文本（照片消息带文字说明时也显示）
        // Phase Q11: 富文本渲染 — 有实体时用 Text+Span，否则纯文本
        if (this.message.content.size > 0 && this.message.content != this.message.mediaDescription && this.message.messageType != "contact") {
            if (this.hasRichTextEntities()) {
                richTextContent(isSent)
            } else {
                Text(this.message.content)
                    .fontSize(16)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x000000 })
                    .padding(left: 12, right: 12, top: 8)
            }
        }

        // Phase Q5: 网页预览（在消息文本之后、底部之前）
        if (this.message.webPageTitle.size > 0 || this.message.webPageDescription.size > 0) {
            webPreviewContent(isSent)
        }
        
        // 底部信息栏
        // Phase P6-3: 仅分组末条或独立消息显示时间戳
        if (this.message.isLastInGroup || this.message.isSingleMessage) {
            Row {
                if (this.message.isEdited) {
                    Text("edited")
                        .fontSize(11)
                        .fontColor(if (isSent) { 0xFFFFFF } else { 0x999999 })
                        .opacity(if (isSent) { 0.6 } else { 1.0 })
                        .margin(right: 4)
                }
                Text(this.message.time)
                    .fontSize(11)
                    .fontColor(if (isSent) { 0xFFFFFF } else { 0x999999 })
                    .opacity(if (isSent) { 0.7 } else { 1.0 })
                if (!isSent && this.message.views > 0) {
                    Text(" | ${this.message.views} views")
                        .fontSize(11)
                        .fontColor(0x999999)
                }
                // Phase P5-11: 发送状态图标 — 已读蓝色双勾 / 已发灰色双勾
                if (isSent) {
                    if (this.message.status == "sending") {
                        Text(" ...")
                            .fontSize(11)
                            .fontColor(0xFFFFFF)
                            .opacity(0.5)
                    } else if (this.message.status == "failed") {
                        Text(" !")
                            .fontSize(11)
                            .fontColor(0xFF3B30)
                    } else if (this.message.status == "read") {
                        Text(" ✓✓")
                            .fontSize(11)
                            .fontColor(0x5AC8FA)
                    } else {
                        Text(" ✓✓")
                            .fontSize(11)
                            .fontColor(0xFFFFFF)
                            .opacity(0.6)
                    }
                }
            }
            .padding(left: 12, right: 12, top: 2, bottom: 8)
            .justifyContent(FlexAlign.End)
        }
        
        // Reactions 显示
        if (!this.message.reactions.isEmpty()) {
            MessageReactions(
                reactions: this.message.reactions,
                isSent: isSent,
                onReactionTap: { emoji: String =>
                    this.onReactionTap(emoji)
                },
                onAddReaction: { =>
                    this.onLongPress()
                }
            )
        }
    }
    
    // ==================== Phase P6-3: 分组辅助方法 ====================
    
    /**
     * 根据分组位置返回气泡圆角半径
     * - 独立消息: 16（完全圆角）
     * - 分组首条/末条: 12（略小）
     * - 中间消息: 6（紧凑连续感）
     */
    private func getGroupBorderRadius(): Int64 {
        if (this.message.isSingleMessage) { return 16 }
        if (this.message.isMiddleInGroup) { return 6 }
        return 12
    }
    
    /**
     * 根据分组位置返回消息上方间距
     * - 同组内消息: 1vp（极小间距）
     * - 不同组/首条: 4vp（正常间距）
     * - 有日期分隔线: 0vp（日期线自带间距）
     */
    private func getGroupTopPadding(): Int64 {
        if (this.message.showDateSeparator) { return 0 }
        if (this.message.isFirstInGroup || this.message.isSingleMessage) { return 4 }
        return 1
    }
    
    private func getGroupBottomPadding(): Int64 {
        if (this.message.isLastInGroup || this.message.isSingleMessage) { return 4 }
        return 1
    }
    
    // ==================== 主 build ====================
    
    public func build() {
        Column {
            // Phase P6-3: 日期分隔线
            if (this.message.showDateSeparator) {
                Row {
                    Text(this.message.dateSeparatorText)
                        .fontSize(12)
                        .fontColor(0xFFFFFF)
                        .padding(left: 12, right: 12, top: 4, bottom: 4)
                        .backgroundColor(0xB0B0B0)
                        .borderRadius(10)
                }
                .width(100.percent)
                .justifyContent(FlexAlign.Center)
                .padding(top: 12, bottom: 8)
            }
            
            Row {
                if (this.message.isCallMessage) {
                    // ==================== Phase T3: 通话消息（居中显示）====================
                    Row {
                        callMessageContent()
                    }
                    .width(100.percent)
                    .justifyContent(FlexAlign.Center)
                } else if (this.message.isSent) {
                    // ==================== 发送的消息（右对齐，蓝色）====================
                    Row {
                        Column {
                            messageContent(true)
                        }
                        .backgroundColor(if (this.message.messageType == "sticker") { 0x00000000 } else { 0x317AFF })
                        .borderRadius(this.getGroupBorderRadius())
                        .alignItems(HorizontalAlign.End)
                        .constraintSize(maxWidth: 80.percent)
                    }
                    .width(100.percent)
                    .justifyContent(FlexAlign.End)
                } else {
                    // ==================== 接收的消息（左对齐，灰色）====================
                    Row {
                        Column {
                            messageContent(false)
                        }
                        .backgroundColor(if (this.message.messageType == "sticker") { 0x00000000 } else { 0xF0F0F0 })
                        .borderRadius(this.getGroupBorderRadius())
                        .alignItems(HorizontalAlign.Start)
                        .constraintSize(maxWidth: 80.percent)
                    }
                    .width(100.percent)
                    .justifyContent(FlexAlign.Start)
                }
            }
            .width(100.percent)
            .padding(left: 12, right: 12)
        }
        .width(100.percent)
        .padding(top: this.getGroupTopPadding(), bottom: this.getGroupBottomPadding())
        // Phase P0-3: 500ms 定时器自动触发长按菜单（无需下拖/松手）
        .onTouch({ evt =>
            match (evt.eventType) {
                case TouchType.Down =>
                    if (evt.touches.size > 0) {
                        this.touchStartX = evt.touches[0].x
                        this.touchStartY = evt.touches[0].y
                    }
                    this.longPressTimerActive = true
                    spawn {
                        sleep(500 * Duration.millisecond)
                        if (this.longPressTimerActive) {
                            launch {
                                this.longPressTimerActive = false
                                this.onLongPress()
                            }
                        }
                    }
                case TouchType.Move =>
                    if (evt.touches.size > 0 && this.longPressTimerActive) {
                        let dx = evt.touches[0].x - this.touchStartX
                        let dy = evt.touches[0].y - this.touchStartY
                        let dist = dx * dx + dy * dy
                        if (dist > 100.0) {
                            this.longPressTimerActive = false
                        }
                    }
                case TouchType.Up =>
                    this.longPressTimerActive = false
                case TouchType.Cancel =>
                    this.longPressTimerActive = false
                case _ => ()
            }
        })
    }
}

/**
 * 格式化文件大小为可读字符串
 */
func formatFileSize(bytes: Int64): String {
    if (bytes < 1024) {
        return "${bytes} B"
    } else if (bytes < 1048576) {
        let kb = bytes / 1024
        return "${kb} KB"
    } else if (bytes < 1073741824) {
        let mb = bytes / 1048576
        let remainder = (bytes % 1048576) / 104858  // 一位小数
        return "${mb}.${remainder} MB"
    } else {
        let gb = bytes / 1073741824
        return "${gb} GB"
    }
}

/**
 * 格式化时长（秒 → M:SS）
 */
func formatDurationSec(seconds: Int32): String {
    let mins = seconds / 60
    let secs = seconds % 60
    let sStr = if (secs < 10) { "0${secs}" } else { "${secs}" }
    return "${mins}:${sStr}"
}
