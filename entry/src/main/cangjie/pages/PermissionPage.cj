package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.{getPermissionsService, getGlobalAbilityContext}
import ohos_app_cangjie_entry.services.PermissionType
import kit.AbilityKit.Want

/**
 * PermissionPage — 权限设置页面 (TPERM-UI-1)
 *
 * 对应 iOS PermissionController
 * 显示权限列表：Camera, Microphone, Contacts, Location, PhotoLibrary, Notifications
 * 每项显示状态，点击可请求权限
 */
@Component
public class PermissionPage {
    @Consume var pageStack: NavPathStack

    @State var cameraGranted: Bool = false
    @State var micGranted: Bool = false
    @State var contactsGranted: Bool = false
    @State var locationGranted: Bool = false
    @State var photoGranted: Bool = false
    @State var notifyGranted: Bool = false
    @State var loadingPerm: String = ""

    protected override func aboutToAppear(): Unit {
        this.refreshAllPerms()
    }

    private func refreshAllPerms(): Unit {
        let svc = getPermissionsService()
        this.cameraGranted = svc.checkPermission(PermissionType.Camera)
        this.micGranted = svc.checkPermission(PermissionType.Microphone)
        this.contactsGranted = svc.checkPermission(PermissionType.Contacts)
        this.locationGranted = svc.checkPermission(PermissionType.Location)
        this.photoGranted = svc.checkPermission(PermissionType.PhotoLibrary)
        this.notifyGranted = svc.checkPermission(PermissionType.Notifications)
    }

    private func requestPerm(pt: PermissionType, label: String): Unit {
        if (this.loadingPerm.size > 0) { return }
        this.loadingPerm = label
        let svc = getPermissionsService()
        svc.requestPermission(pt, { granted: Bool =>
            launch {
                this.loadingPerm = ""
                this.refreshAllPerms()
                if (granted) {
                    Hilog.info(0, "CjTelegram", "[PermissionPage] Granted: ${label}")
                } else {
                    match (pt) {
                        case PermissionType.Notifications => this.openAppSettings()
                        case _ => ()
                    }
                }
            }
        })
    }

    private func openAppSettings(): Unit {
        match (getGlobalAbilityContext()) {
            case Some(ctx) =>
                try {
                    let want = Want(action: "ohos.want.action.APPLICATION_DETAILS_SETTINGS", uri: "package:ohos_app_cangjie_entry")
                    ctx.startAbility(want)
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[PermissionPage] openSettings failed: ${e}")
                }
            case None => ()
        }
    }

    @Builder
    private func permRow(icon: String, label: String, granted: Bool, pt: PermissionType) {
        ListItem {
            Row {
                Column {
                    Text(icon)
                        .fontSize(20)
                }
                .width(36)
                .height(36)
                .borderRadius(8)
                .backgroundColor(0xE8E8ED)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .margin(right: 16)

                Text(label)
                    .fontSize(17)
                    .fontColor(0x000000)
                    .layoutWeight(1)

                Text(if (granted) { "Allowed" } else { "Not allowed" })
                    .fontSize(15)
                    .fontColor(if (granted) { 0x34C759 } else { 0x8E8E93 })

                if (this.loadingPerm == label) {
                    LoadingProgress().width(24).height(24).color(0x317AFF).margin(left: 8)
                } else if (!granted) {
                    Text("Allow")
                        .fontSize(15)
                        .fontColor(0x317AFF)
                        .margin(left: 12)
                        .onClick({ _evt => this.requestPerm(pt, label) })
                }
            }
            .width(100.percent)
            .height(52)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)
            .onClick({ _evt =>
                if (!granted && this.loadingPerm.size == 0) {
                    this.requestPerm(pt, label)
                }
            })
        }
    }

    public func build() {
        NavDestination() {
            Column {
                Row {
                    Text("← Back")
                        .fontSize(17)
                        .fontColor(0x317AFF)
                        .onClick({ _evt => this.pageStack.pop() })
                    Blank().layoutWeight(1)
                    Text("Permissions")
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0x000000)
                    Blank().layoutWeight(1)
                }
                .width(100.percent)
                .height(56)
                .padding(left: 16, right: 16)
                .backgroundColor(0xF7F7F7)
                .alignItems(VerticalAlign.Center)

                Divider().color(0xE5E5EA).strokeWidth(0.5)

                List {
                    ListItem {
                        Text("Allow Telegram to access these features.")
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .width(100.percent)
                            .padding(16)
                    }
                    this.permRow("📷", "Camera", this.cameraGranted, PermissionType.Camera)
                    this.permRow("🎤", "Microphone", this.micGranted, PermissionType.Microphone)
                    this.permRow("👥", "Contacts", this.contactsGranted, PermissionType.Contacts)
                    this.permRow("📍", "Location", this.locationGranted, PermissionType.Location)
                    this.permRow("🖼", "Photo Library", this.photoGranted, PermissionType.PhotoLibrary)
                    this.permRow("🔔", "Notifications", this.notifyGranted, PermissionType.Notifications)
                }
                .width(100.percent)
                .layoutWeight(1)
                .backgroundColor(0xFFFFFF)
                .divider(ListDividerOptions(strokeWidth: 0.5, color: 0xE5E5EA, startMargin: 61, endMargin: 0))
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xF2F2F7)
        }
    }
}
