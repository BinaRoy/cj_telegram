package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import std.collection.ArrayList
import ohos_app_cangjie_entry.models.ReactionData

/**
 * 消息反应组件（Phase H6）
 * 
 * 对应 TelegramHarmony MessageReactions.ets
 * 
 * 功能:
 * - 显示消息的 emoji 反应列表（气泡行）
 * - 每个气泡显示 emoji + 数量，已选中的蓝色高亮
 * - 点击气泡触发 onReactionTap 回调（切换反应）
 * - "+" 按钮触发 onAddReaction 回调（打开反应选择器）
 */
@Component
public class MessageReactions {
    // 反应数据列表
    public var reactions: ArrayList<ReactionData> = ArrayList<ReactionData>()
    // 是否为发送的消息（影响颜色方案）
    public var isSent: Bool = false
    // 点击已有反应的回调
    public var onReactionTap: (String) -> Unit = { _emoji: String => }
    // 点击 "+" 添加反应的回调
    public var onAddReaction: () -> Unit = { => }
    
    public func build() {
        if (!this.reactions.isEmpty()) {
            Row(space: 4.vp) {
                ForEach(this.reactions.toArray(), { reaction: ReactionData, _index: Int64 =>
                    // 单个反应气泡（显示 emoji + 首字母缩写或数量）
                    Row(space: 2.vp) {
                        Text(reaction.emoji)
                            .fontSize(14)
                        
                        // 优先显示回复者首字母（如 "HY"），否则显示数量
                        if (reaction.peerInitials.size > 0) {
                            Text(reaction.peerInitials)
                                .fontSize(11)
                                .fontWeight(FontWeight.Medium)
                                .fontColor(if (reaction.isSelected) { 0x0088CC } else {
                                    if (this.isSent) { 0xFFFFFF } else { 0x666666 }
                                })
                        } else if (reaction.count > 1) {
                            Text("${reaction.count}")
                                .fontSize(12)
                                .fontColor(if (reaction.isSelected) { 0x0088CC } else {
                                    if (this.isSent) { 0xFFFFFF } else { 0x666666 }
                                })
                        }
                    }
                    .padding(left: 6, right: 6, top: 3, bottom: 3)
                    .backgroundColor(if (reaction.isSelected) {
                        if (this.isSent) { 0x2060B0 } else { 0xE3F2FD }
                    } else {
                        if (this.isSent) { 0x2873D4 } else { 0xF2F2F7 }
                    })
                    .borderRadius(12)
                    .border(
                        width: if (reaction.isSelected) { 1 } else { 0 },
                        color: if (this.isSent) { 0x80FFFFFF } else { 0x0088CC }
                    )
                    .onClick({ evt =>
                        this.onReactionTap(reaction.emoji)
                    })
                })
                
                // "+" 添加反应按钮
                Row {
                    Text("+")
                        .fontSize(14)
                        .fontColor(if (this.isSent) { 0xFFFFFF } else { 0x8E8E93 })
                }
                .width(24)
                .height(22)
                .backgroundColor(if (this.isSent) { 0x2873D4 } else { 0xF2F2F7 })
                .borderRadius(11)
                .justifyContent(FlexAlign.Center)
                .alignItems(VerticalAlign.Center)
                .onClick({ evt =>
                    this.onAddReaction()
                })
            }
            .padding(left: 8, right: 8, top: 4, bottom: 0)
        }
    }
}

/**
 * 快速反应栏组件（Phase H6 增强版）
 * 
 * 对应 TelegramHarmony MessageContextMenu 顶部的快速反应行
 * 
 * 功能:
 * - 长按消息后显示在消息上方
 * - 默认显示 7 个常用 emoji 快速反应 + 展开按钮
 * - 点击展开按钮后显示全部 17 个 Telegram 标准免费 emoji
 * - 点击 emoji 后直接发送反应
 * 
 * Telegram 标准免费反应列表（17个）:
 * 👍 👎 ❤️ 🔥 🎉 🤩 😱 😁 😢 🙏 🤔 🤯 🥰 🤮 💩 🤬 👏
 */
@Component
public class QuickReactionBar {
    // 选中 emoji 的回调
    public var onSelectReaction: (String) -> Unit = { _emoji: String => }
    // 关闭回调
    public var onClose: () -> Unit = { => }
    // 是否展开显示全部 emoji
    @State var showExpanded: Bool = false
    
    public func build() {
        Column {
            if (this.showExpanded) {
                // ==================== 展开模式：全部 17 个免费 emoji ====================
                Column(space: 8.vp) {
                    // 第一行: 9 个
                    Row(space: 2.vp) {
                        Text("👍").fontSize(28).onClick({ evt => this.onSelectReaction("👍") })
                        Text("👎").fontSize(28).onClick({ evt => this.onSelectReaction("👎") })
                        Text("❤️").fontSize(28).onClick({ evt => this.onSelectReaction("❤️") })
                        Text("🔥").fontSize(28).onClick({ evt => this.onSelectReaction("🔥") })
                        Text("🎉").fontSize(28).onClick({ evt => this.onSelectReaction("🎉") })
                        Text("🤩").fontSize(28).onClick({ evt => this.onSelectReaction("🤩") })
                        Text("😱").fontSize(28).onClick({ evt => this.onSelectReaction("😱") })
                        Text("😁").fontSize(28).onClick({ evt => this.onSelectReaction("😁") })
                        Text("😢").fontSize(28).onClick({ evt => this.onSelectReaction("😢") })
                    }
                    // 第二行: 8 个 + 收起按钮
                    Row(space: 2.vp) {
                        Text("🙏").fontSize(28).onClick({ evt => this.onSelectReaction("🙏") })
                        Text("🤔").fontSize(28).onClick({ evt => this.onSelectReaction("🤔") })
                        Text("🤯").fontSize(28).onClick({ evt => this.onSelectReaction("🤯") })
                        Text("🥰").fontSize(28).onClick({ evt => this.onSelectReaction("🥰") })
                        Text("🤮").fontSize(28).onClick({ evt => this.onSelectReaction("🤮") })
                        Text("💩").fontSize(28).onClick({ evt => this.onSelectReaction("💩") })
                        Text("🤬").fontSize(28).onClick({ evt => this.onSelectReaction("🤬") })
                        Text("👏").fontSize(28).onClick({ evt => this.onSelectReaction("👏") })
                        // 收起按钮
                        Text("✕")
                            .fontSize(18)
                            .fontColor(0x999999)
                            .width(32)
                            .height(32)
                            .textAlign(TextAlign.Center)
                            .backgroundColor(0xF0F0F0)
                            .borderRadius(16)
                            .onClick({ evt =>
                                this.showExpanded = false
                            })
                    }
                }
                .padding(left: 10, right: 10, top: 8, bottom: 8)
                .backgroundColor(0xFFFFFF)
                .borderRadius(20)
                .shadow(
                    radius: 10.00,
                    color: 0x26000000,
                    offsetX: 0.0,
                    offsetY: 2.0
                )
            } else {
                // ==================== 默认模式：7 个快速 emoji + 展开按钮 ====================
                Row(space: 4.vp) {
                    Text("👍").fontSize(28).onClick({ evt => this.onSelectReaction("👍") })
                    Text("❤️").fontSize(28).onClick({ evt => this.onSelectReaction("❤️") })
                    Text("🔥").fontSize(28).onClick({ evt => this.onSelectReaction("🔥") })
                    Text("🎉").fontSize(28).onClick({ evt => this.onSelectReaction("🎉") })
                    Text("😢").fontSize(28).onClick({ evt => this.onSelectReaction("😢") })
                    Text("🙏").fontSize(28).onClick({ evt => this.onSelectReaction("🙏") })
                    Text("👎").fontSize(28).onClick({ evt => this.onSelectReaction("👎") })
                    // 展开按钮
                    Text("›")
                        .fontSize(22)
                        .fontColor(0x999999)
                        .fontWeight(FontWeight.Bold)
                        .width(32)
                        .height(32)
                        .textAlign(TextAlign.Center)
                        .backgroundColor(0xF0F0F0)
                        .borderRadius(16)
                        .onClick({ evt =>
                            this.showExpanded = true
                        })
                }
                .padding(left: 12, right: 12, top: 8, bottom: 8)
                .backgroundColor(0xFFFFFF)
                .borderRadius(20)
                .shadow(
                    radius: 10.00,
                    color: 0x26000000,
                    offsetX: 0.0,
                    offsetY: 2.0
                )
            }
        }
    }
}
