package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import ohos_app_cangjie_entry.services.PermissionType

/**
 * PermissionPageNode — 权限项节点组件 (TPERM-UI-2)
 *
 * 对应 iOS PermissionContentNode
 * 单个权限项的 UI 展示：图标、标题、说明、按钮
 * 用于在 Settings 或其他页面中嵌入权限请求卡片
 */
@Component
public class PermissionPageNode {
    public var permType: PermissionType = PermissionType.Camera
    public var title: String = "Camera Access"
    public var text: String = "Allow Telegram to access your camera."
    public var buttonTitle: String = "Allow"
    public var isGranted: Bool = false
    public var onAllow: () -> Unit = { => }
    public var onSkip: () -> Unit = { => }

    private func getIconEmoji(): String {
        match (this.permType) {
            case PermissionType.Camera => return "📷"
            case PermissionType.Microphone => return "🎤"
            case PermissionType.Contacts => return "👥"
            case PermissionType.Location => return "📍"
            case PermissionType.PhotoLibrary => return "🖼"
            case PermissionType.Notifications => return "🔔"
        }
    }

    public func build() {
        Column {
            Row {
                Column {
                    Text(this.getIconEmoji())
                        .fontSize(24)
                }
                .width(44)
                .height(44)
                .borderRadius(10)
                .backgroundColor(0xE8E8ED)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .margin(right: 16)

                Column {
                    Text(this.title)
                        .fontSize(17)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(0x000000)
                    if (this.text.size > 0) {
                        Text(this.text)
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .maxLines(2)
                            .textOverflow(TextOverflow.Ellipsis)
                            .margin(top: 2)
                    }
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
            }
            .width(100.percent)
            .padding(16)
            .alignItems(VerticalAlign.Center)
            .onClick({ _evt =>
                if (this.isGranted) {
                    this.onSkip()
                } else {
                    this.onAllow()
                }
            })

            Row {
                if (!this.isGranted) {
                    Text("Skip")
                        .fontSize(15)
                        .fontColor(0x8E8E93)
                        .onClick({ _evt => this.onSkip() })
                    Text(this.buttonTitle)
                        .fontSize(15)
                        .fontColor(0x317AFF)
                        .fontWeight(FontWeight.Medium)
                        .margin(left: 16)
                        .onClick({ _evt => this.onAllow() })
                } else {
                    Text("Allowed")
                        .fontSize(15)
                        .fontColor(0x34C759)
                }
            }
            .width(100.percent)
            .padding(left: 16, right: 16, bottom: 12)
        }
        .width(100.percent)
        .backgroundColor(0xFFFFFF)
        .borderRadius(12)
    }
}
