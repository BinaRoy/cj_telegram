package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import ohos_app_cangjie_entry.services.*

/**
 * ContactsPeerComponent — 联系人项组件（可复用列表项）
 *
 * 对应 iOS ContactsPeerItem.swift
 * 布局: 头像(圆形) + 名字(加粗) + 上次在线(灰色) + 可选右侧操作
 *
 * 使用 ContactsPeerService 获取头像 URL，不重复实现联系人逻辑。
 */
@Component
public class ContactsPeerComponent {
    // 联系人数据
    var contact: ContactDisplayData = ContactDisplayData()

    // 点击回调
    public var onClick: () -> Unit = { => }

    // 长按回调
    public var onLongPress: () -> Unit = { => }

    // 长按检测
    @State var touchDownTime: Int64 = 0

    private func getAvatarUrl(): String {
        return getContactsPeerService().getAvatarUrl(this.contact.userId)
    }

    private func getAvatarColor(): UInt32 {
        return getContactsPeerService().getAvatarColor(this.contact.userId)
    }

    private func hasAvatarPhoto(): Bool {
        return this.getAvatarUrl().size > 0
    }

    public func build() {
        Row {
            // 头像区域
            Stack(alignContent: Alignment.BottomEnd) {
                if (this.hasAvatarPhoto()) {
                    Image(this.getAvatarUrl())
                        .width(40)
                        .height(40)
                        .borderRadius(20)
                        .objectFit(ImageFit.Cover)
                } else {
                    Column {
                        Text(this.contact.getAvatarInitials())
                            .fontSize(if (this.contact.getAvatarInitials().size > 1) { 15 } else { 18 })
                            .fontWeight(FontWeight.Medium)
                            .fontColor(0xFFFFFF)
                    }
                    .width(40)
                    .height(40)
                    .borderRadius(20)
                    .backgroundColor(this.getAvatarColor())
                    .justifyContent(FlexAlign.Center)
                }
                if (this.contact.isOnline) {
                    Column {}
                        .width(10)
                        .height(10)
                        .borderRadius(5)
                        .backgroundColor(0xFF4CD964)
                        .border(width: 2, color: 0xFFFFFFFF)
                }
            }
            .width(40)
            .height(40)
            .margin(right: 14)

            // 名字 + 状态
            Column {
                Text(this.contact.getDisplayName())
                    .fontSize(17)
                    .fontColor(0x000000)
                    .fontWeight(FontWeight.Regular)
                    .maxLines(1)
                    .textOverflow(TextOverflow.Ellipsis)
                Text(this.contact.getLastSeenText())
                    .fontSize(14)
                    .fontColor(if (this.contact.isOnline) { 0x317AFF } else { 0x8E8E93 })
                    .margin(top: 2)
                    .maxLines(1)
                    .textOverflow(TextOverflow.Ellipsis)
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
        }
        .width(100.percent)
        .height(60)
        .padding(left: 16, right: 16)
        .alignItems(VerticalAlign.Center)
        .onClick({ _evt =>
            this.onClick()
        })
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
