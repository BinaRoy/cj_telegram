package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*

/**
 * 可选用户节点组件 (SelectablePeerNode)
 *
 * 仓颉 UI 组件：显示用户头像、名称，支持点击选择/取消。
 * 参考 iOS: Telegram-iOS/submodules/SelectablePeerNode/Sources/SelectablePeerNode.swift
 *
 * 布局:
 * ┌─────────────────────────────────────┐
 * │     [头像]                          │
 * │     显示名称              [✓]      │
 * └─────────────────────────────────────┘
 */
@Component
public class SelectablePeerComponent {
    var peerId: Int64 = 0
    var displayName: String = ""
    var avatarUrl: String = ""
    var avatarColor: Int64 = 0x317AFF
    var isOnline: Bool = false

    var isSelected: Bool = false

    /** 紧凑列表模式：横向布局 (头像|名称|勾选)，用于 CreateGroupPage 等列表场景 */
    public var compact: Bool = false

    public var onToggleSelection: (Int64) -> Unit = { _: Int64 => }

    private func getInitials(): String {
        if (this.displayName.size == 0) { return "?" }
        let runes = this.displayName.toRuneArray()
        if (runes.size == 0) { return "?" }
        return runes[0].toString().toAsciiUpper()
    }

    private func handleTap(): Unit {
        let _ = this.onToggleSelection(this.peerId)
    }

    public func build() {
        if (this.compact) {
            Row {
                Row {
                    if (this.isSelected) {
                        Text("✓")
                            .fontSize(14)
                            .fontColor(0xFFFFFF)
                    }
                }
                .width(24)
                .height(24)
                .borderRadius(12)
                .backgroundColor(if (this.isSelected) { 0x317AFF } else { 0xE0E0E0 })
                .justifyContent(FlexAlign.Center)
                .alignItems(VerticalAlign.Center)
                .margin(right: 12)

                if (this.avatarUrl.size > 0) {
                    Image(this.avatarUrl)
                        .width(40)
                        .height(40)
                        .borderRadius(20)
                        .objectFit(ImageFit.Cover)
                        .margin(right: 12)
                } else {
                    Column {
                        Text(this.getInitials())
                            .fontSize(16)
                            .fontColor(0xFFFFFF)
                    }
                    .width(40)
                    .height(40)
                    .borderRadius(20)
                    .backgroundColor(this.avatarColor)
                    .justifyContent(FlexAlign.Center)
                    .margin(right: 12)
                }

                Text(this.displayName)
                    .fontSize(16)
                    .fontColor(0x000000)
                    .layoutWeight(1)
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)
            .onClick({ _evt: ClickEvent =>
                this.handleTap()
            })
        } else {
            Column {
                Column {
                    Stack(alignContent: Alignment.BottomEnd) {
                        if (this.avatarUrl.size > 0) {
                            Image(this.avatarUrl)
                                .width(60)
                                .height(60)
                                .borderRadius(30)
                                .objectFit(ImageFit.Cover)
                        } else {
                            Column {
                                Text(this.getInitials())
                                    .fontSize(24)
                                    .fontWeight(FontWeight.Medium)
                                    .fontColor(0xFFFFFF)
                            }
                            .width(60)
                            .height(60)
                            .borderRadius(30)
                            .backgroundColor(this.avatarColor)
                            .justifyContent(FlexAlign.Center)
                        }

                        if (this.isSelected) {
                            Column {
                                Text("✓")
                                    .fontSize(14)
                                    .fontColor(0xFFFFFF)
                            }
                            .width(22)
                            .height(22)
                            .borderRadius(11)
                            .backgroundColor(0x007AFF)
                            .justifyContent(FlexAlign.Center)
                            .margin(right: -4, bottom: -4)
                        }
                    }
                    .width(60)
                    .height(60)

                    Text(this.displayName)
                        .fontSize(11)
                        .fontColor(if (this.isSelected) { 0x007AFF } else { 0x000000 })
                        .maxLines(2)
                        .textOverflow(TextOverflow.Ellipsis)
                        .textAlign(TextAlign.Center)
                        .margin(top: 4)
                        .width(80)
                }
                .onClick({ _evt: ClickEvent =>
                    this.handleTap()
                })
            }
            .width(80)
            .padding(8)
        }
    }
}
