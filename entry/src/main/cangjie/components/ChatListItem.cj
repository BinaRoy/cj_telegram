package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import ohos_app_cangjie_entry.models.Chat

/**
 * 聊天列表项组件（Phase E 增强版）
 * 
 * 参照 TelegramHarmony ChatListItemView.ets
 * 
 * 新增:
 * - 置顶图标
 * - 静音图标
 * - 草稿文字前缀
 * - 在线状态指示器
 * - 自己发出的消息标记
 * - 长按回调
 * - 未读数 99+ 处理
 * 
 * 布局:
 * ┌───────────────────────────────────────────────────────┐
 * │ [头像🟢]  📌 联系人名称              下午 3:42       │
 * │           ✓ Draft: 草稿... / 消息内容   🔇 [2]       │
 * └───────────────────────────────────────────────────────┘
 */
@Component
public class ChatListItem {
    // 聊天数据（注意: @Prop 与 primitive 不兼容时用 var，参考 Avatar.cj）
    @Prop var chat: Chat
    
    // 是否显示 typing 指示（对方正在输入）
    var isTyping: Bool = false
    
    // 点击回调
    public var onClick: () -> Unit = { => }
    
    // 长按回调
    public var onLongPress: () -> Unit = { => }
    // 长按检测状态（gesture API 当前 SDK 不可用，使用 onTouch 模拟）
    @State var touchDownTime: Int64 = 0
    
    private func getDraftPreview(): String {
        let draft = this.chat.draftText
        if (draft.size > 50) {
            let runes = draft.toRuneArray()
            var preview = ""
            var count: Int64 = 0
            for (r in runes) {
                if (count >= 50) { break }
                preview = preview + r.toString()
                count = count + 1
            }
            return preview + "..."
        }
        return draft
    }

    public func build() {
        Row {
            // 1. 头像区域 — 使用 Avatar 组件 (Phase L3)
            Avatar(
                avatarUrl: this.chat.avatarLocalPath,
                displayName: this.chat.name,
                avatarSize: 54,
                avatarColor: this.chat.avatarColor,
                isOnline: this.chat.isOnline && !this.chat.isGroup && !this.chat.isChannel,
                showOnlineIndicator: !this.chat.isGroup && !this.chat.isChannel
            )
            
            // 2. 中间内容区域
            Column {
                // 2.1 第一行：置顶图标 + 名称 + 时间
                Row {
                    Row {
                        // 置顶图标
                        if (this.chat.isPinned) {
                            Text("📌")
                                .fontSize(12)
                                .margin(right: 4)
                        }
                        
                        // 名称
                        Text(this.chat.name)
                            .fontSize(16)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(0x000000)
                            .maxLines(1)
                            .textOverflow(TextOverflow.Ellipsis)
                            .layoutWeight(1)
                    }
                    .layoutWeight(1)
                    
                    // 时间（有未读消息时用蓝色）
                    Text(this.chat.time)
                        .fontSize(13)
                        .fontColor(if (this.chat.unreadCount > 0) { 0x317AFF } else { 0x8E8E93 })
                        .margin(left: 8)
                }
                .width(100.percent)
                
                // 2.2 第二行：消息预览 + 未读角标
                Row {
                    // 发送状态（自己发的消息，草稿时不显示）
                    if (this.chat.draftText.size == 0 && this.chat.lastMessageOutgoing) {
                        Text("✓")
                            .fontSize(12)
                            .fontColor(if (this.chat.lastMessageRead) { 0x317AFF } else { 0x8E8E93 })
                            .margin(right: 4)
                    }
                    
                    // 消息预览（typing > 草稿 > 普通消息）
                    if (this.isTyping && this.chat.draftText.size == 0) {
                        Text("typing...")
                            .fontSize(14)
                            .fontColor(0x317AFF)
                            .layoutWeight(1)
                            .maxLines(1)
                            .textOverflow(TextOverflow.Ellipsis)
                    } else if (this.chat.draftText.size > 0) {
                        Text("Draft: ")
                            .fontSize(13)
                            .fontColor(0xDD4B39)
                        Text(this.getDraftPreview())
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                            .maxLines(1)
                            .textOverflow(TextOverflow.Ellipsis)
                            .layoutWeight(1)
                    } else {
                        Text(this.chat.lastMessage)
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .layoutWeight(1)
                            .maxLines(1)
                            .textOverflow(TextOverflow.Ellipsis)
                    }
                    
                    // 静音图标 + 未读角标
                    Row {
                        if (this.chat.isMuted) {
                            Text("🔇")
                                .fontSize(12)
                                .margin(right: 4)
                        }
                        
                        if (this.chat.unreadCount > 0) {
                            Text(if (this.chat.unreadCount > 99) { "99+" } else { "${this.chat.unreadCount}" })
                                .fontSize(12)
                                .fontColor(0xFFFFFF)
                                .fontWeight(FontWeight.Medium)
                                .padding(left: 6, right: 6, top: 2, bottom: 2)
                                .backgroundColor(if (this.chat.isMuted) { 0x8E8E93 } else { 0x317AFF })
                                .borderRadius(10)
                        }
                    }
                    .margin(left: 8)
                }
                .width(100.percent)
                .margin(top: 4)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            .margin(left: 12)
        }
        .width(100.percent)
        .padding(left: 16, right: 16, top: 10, bottom: 10)
        .backgroundColor(if (this.chat.isPinned) { 0xF8F8F8 } else { 0xFFFFFF })
        .onClick({ evt =>
            this.onClick()
        })
        // 使用 onTouch 模拟长按（gesture API 当前 SDK 不可用）
        .onTouch({ evt =>
            match (evt.eventType) {
                case TouchType.Down =>
                    this.touchDownTime = evt.timestamp
                case TouchType.Up =>
                    let duration = evt.timestamp - this.touchDownTime
                    if (duration > 500_000_000) {
                        this.onLongPress()
                    }
                    this.touchDownTime = 0
                case _ => ()
            }
        })
    }
}
