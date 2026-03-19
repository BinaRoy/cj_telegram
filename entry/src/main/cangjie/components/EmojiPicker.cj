package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import std.collection.ArrayList

/**
 * EmojiPicker — Emoji 表情选择器组件 (Phase I2)
 * 
 * 对应 TelegramHarmony EmojiPicker.ets
 * 
 * 功能:
 * - 8 个分类标签 (笑脸/手势/爱心/动物/食物/活动/物品/符号)
 * - 最近使用 emoji
 * - 点击 emoji 发送回调
 */
@Component
public class EmojiPicker {
    @State var selectedCategory: Int64 = 0

    // 回调
    var onSelectEmoji: (String) -> Unit = { _emoji: String => }
    var onClose: () -> Unit = { => }

    public func build() {
        Column {
            // ===== 标题行 =====
            Row {
                Text("Emoji")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)

                Blank()

                Text("✕")
                    .fontSize(20)
                    .fontColor(0x8E8E93)
                    .onClick({ evt =>
                        this.onClose()
                    })
            }
            .width(100.percent)
            .height(44)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)

            // ===== 最近使用 =====
            Column {
                Text("最近使用")
                    .fontSize(12)
                    .fontColor(0x8E8E93)
                    .margin(left: 12, top: 8, bottom: 4)

                Flex(wrap: FlexWrap.Wrap) {
                    ForEach(getRecentEmojis(), { emoji: String, _idx: Int64 =>
                        Text(emoji)
                            .fontSize(28)
                            .width(44)
                            .height(44)
                            .textAlign(TextAlign.Center)
                            .onClick({ evt =>
                                this.onSelectEmoji(emoji)
                            })
                    })
                }
                .width(100.percent)
                .padding(left: 8, right: 8)
            }

            Divider().color(0xE5E5EA).strokeWidth(1)

            // ===== 分类标签 =====
            Scroll {
                Row {
                    ForEach(getCategoryIcons(), { icon: String, index: Int64 =>
                        Column {
                            Text(icon)
                                .fontSize(24)
                                .opacity(if (this.selectedCategory == index) { 1.0 } else { 0.5 })
                        }
                        .width(44)
                        .height(40)
                        .justifyContent(FlexAlign.Center)
                        .alignItems(HorizontalAlign.Center)
                        .backgroundColor(if (this.selectedCategory == index) { 0xFFE3F2FD } else { 0x00FFFFFF })
                        .borderRadius(8)
                        .onClick({ evt =>
                            this.selectedCategory = index
                        })
                    })
                }
                .padding(left: 4, right: 4)
            }
            .scrollable(ScrollDirection.Horizontal)
            .height(48)
            .width(100.percent)

            Divider().color(0xE5E5EA).strokeWidth(1)

            // ===== Emoji 网格 =====
            Scroll {
                Column {
                    Text(getCategoryName(this.selectedCategory))
                        .fontSize(12)
                        .fontColor(0x8E8E93)
                        .margin(left: 12, top: 8, bottom: 4)
                        .width(100.percent)

                    Flex(wrap: FlexWrap.Wrap) {
                        ForEach(getCategoryEmojis(this.selectedCategory), { emoji: String, _idx: Int64 =>
                            Text(emoji)
                                .fontSize(28)
                                .width(44)
                                .height(44)
                                .textAlign(TextAlign.Center)
                                .onClick({ evt =>
                                    this.onSelectEmoji(emoji)
                                })
                        })
                    }
                    .width(100.percent)
                    .padding(left: 8, right: 8, bottom: 20)
                }
            }
            .layoutWeight(1)
        }
        .width(100.percent)
        .height(320)
        .backgroundColor(0xFFFFFF)
        .borderRadius(topLeft: 16, topRight: 16)
    }
}

// ==================== Emoji 数据 ====================

public func getRecentEmojis(): Array<String> {
    return ["😀", "❤️", "👍", "🔥", "😂", "🎉", "💯", "✨"]
}

public func getCategoryIcons(): Array<String> {
    return ["😀", "👋", "❤️", "🐶", "🍎", "⚽", "💡", "🔴"]
}

public func getCategoryName(index: Int64): String {
    let names = ["笑脸", "手势", "爱心", "动物", "食物", "活动", "物品", "符号"]
    if (index >= 0 && index < Int64(names.size)) {
        return names[index]
    }
    return ""
}

public func getCategoryEmojis(index: Int64): Array<String> {
    if (index == 0) {
        return ["😀", "😃", "😄", "😁", "😆", "😅", "🤣", "😂",
                "🙂", "🙃", "😉", "😊", "😇", "🥰", "😍", "🤩",
                "😘", "😗", "😚", "😙", "🥲", "😋", "😛",
                "😜", "🤪", "😝", "🤑", "🤗", "🤭", "🤫", "🤔",
                "🤐", "🤨", "😐", "😑", "😶", "😏", "😒", "🙄",
                "😬", "🤥", "😌", "😔", "😪", "🤤", "😴", "😷"]
    } else if (index == 1) {
        return ["👋", "🤚", "✋", "🖖", "👌", "🤏",
                "✌️", "🤞", "🤟", "🤘", "🤙", "👈", "👉", "👆",
                "👇", "👍", "👎", "✊", "👊", "🤛",
                "🤜", "👏", "🙌", "👐", "🤲", "🤝", "🙏",
                "💪", "🦾", "🦿", "🦵", "🦶", "👂", "🦻", "👃"]
    } else if (index == 2) {
        return ["❤️", "🧡", "💛", "💚", "💙", "💜", "🖤", "🤍",
                "🤎", "💔", "❣️", "💕", "💞", "💓", "💗", "💖",
                "💘", "💝", "💟", "💋", "💌", "💐", "🌹"]
    } else if (index == 3) {
        return ["🐶", "🐱", "🐭", "🐹", "🐰", "🦊", "🐻", "🐼",
                "🐨", "🐯", "🦁", "🐮", "🐷", "🐸", "🐵", "🙈",
                "🙉", "🙊", "🐔", "🐧", "🐦", "🐤", "🦆", "🦅",
                "🦉", "🦇", "🐺", "🐗", "🐴", "🦄", "🐝", "🐛"]
    } else if (index == 4) {
        return ["🍎", "🍐", "🍊", "🍋", "🍌", "🍉", "🍇", "🍓",
                "🍈", "🍒", "🍑", "🍍", "🥝",
                "🍅", "🍆", "🥑", "🥦", "🥒",
                "🌽", "🥕", "🥔", "🍠", "🥐", "🍞"]
    } else if (index == 5) {
        return ["⚽", "🏀", "🏈", "⚾", "🎾", "🏐", "🏉",
                "🎱", "🏓", "🏸", "🏒", "🏑",
                "🏏", "⛳", "🏹", "🎣",
                "🥊", "🥋", "🎽", "🛹", "🛷"]
    } else if (index == 6) {
        return ["💡", "🔦", "📱", "💻", "🖥️", "🖨️",
                "💽", "💾", "💿", "📀", "🎥", "📷",
                "📸", "📹", "📼", "🔍", "🔎", "💰", "💳",
                "💎", "🔧", "🔨", "🛠️", "🔩"]
    } else {
        return ["❤️", "💯", "💢", "💥", "💫", "💦", "💨",
                "💬", "💭", "💤", "🔔", "🔕",
                "🎵", "🎶", "✅", "❌", "❓", "❗", "⭕", "🔴",
                "🟠", "🟡", "🟢", "🔵", "🟣", "⚫", "⚪", "🟤"]
    }
}
