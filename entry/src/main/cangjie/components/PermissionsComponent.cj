package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.{
    getPermissionsService,
    PermissionType
}

/**
 * PermissionsComponent — 权限请求 UI 辅助组件
 *
 * 用于在页面中展示权限未授权时的提示卡片，并提供「授权」按钮触发系统权限弹窗。
 * 用法：在需要权限的页面中嵌入，传入权限类型和回调。
 *
 * 示例:
 *   PermissionsComponent(
 *       permType: PermissionType.Contacts,
 *       title: "需要通讯录权限",
 *       description: "用于邀请好友使用 Telegram",
 *       onGranted: { => this.loadContacts() }
 *   )
 */
@Component
public class PermissionsComponent {
    public var permType: PermissionType = PermissionType.Camera
    public var title: String = "需要权限"
    public var description: String = "此功能需要相应权限才能使用"
    public var buttonText: String = "授权"
    public var onGranted: () -> Unit = { => }

    @State var isRequesting: Bool = false
    @State var isGranted: Bool = false

    private func getPermissionLabel(): String {
        match (this.permType) {
            case PermissionType.Camera => return "相机"
            case PermissionType.Microphone => return "麦克风"
            case PermissionType.Contacts => return "通讯录"
            case PermissionType.Location => return "位置"
            case PermissionType.PhotoLibrary => return "相册"
            case PermissionType.Notifications => return "通知"
        }
    }

    private func requestPermission(): Unit {
        if (this.isRequesting || this.isGranted) {
            return
        }
        this.isRequesting = true
        let svc = getPermissionsService()
        let perm = this.permType
        let grantedCb = this.onGranted
        svc.requestPermission(perm, { granted: Bool =>
            launch {
                this.isRequesting = false
                this.isGranted = granted
                if (granted) {
                    grantedCb()
                }
            }
        })
    }

    private func getButtonText(): String {
        if (this.isRequesting) {
            return "请求中..."
        }
        return this.buttonText
    }

    public func build() {
        if (this.isGranted) {
            Column { }
        } else {
            Column {
                Column {
                    Text(this.title)
                        .fontSize(16)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(0x000000)
                        .width(100.percent)

                    Text(this.description)
                        .fontSize(14)
                        .fontColor(0x666666)
                        .margin(top: 4)
                        .width(100.percent)

                    Button(this.getButtonText())
                        .fontSize(14)
                        .margin(top: 12)
                        .enabled(!this.isRequesting)
                        .onClick({ _ => this.requestPermission() })
                }
                .width(100.percent)
                .padding(16)
                .backgroundColor(0xF5F5F5)
                .borderRadius(8)
            }
            .width(100.percent)
            .padding(left: 16, right: 16)
        }
    }
}
