package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.{getTelegramUpdateService, getGlobalAbilityContext}
import kit.AbilityKit.Want

/**
 * UpdateInfoPage — 应用更新信息页面 (TUPDT-UI-2)
 *
 * 对应 iOS UpdateInfoController
 * 显示版本号、更新内容、下载/打开商店按钮
 * TL: help.getAppUpdate
 */
@Component
public class UpdateInfoPage {
    @Consume var pageStack: NavPathStack

    @State var version: String = ""
    @State var text: String = ""
    @State var url: String = ""
    @State var blocking: Bool = false
    @State var isLoading: Bool = true
    @State var hasUpdate: Bool = false

    protected override func aboutToAppear(): Unit {
        this.loadUpdateInfo()
    }

    private func loadUpdateInfo(): Unit {
        this.isLoading = true
        this.hasUpdate = false
        this.version = ""
        this.text = ""
        this.url = ""
        this.blocking = false
        spawn {
            let service = getTelegramUpdateService()
            let result = service.checkForUpdate("settings")
            launch {
                this.isLoading = false
                this.hasUpdate = result.hasUpdate
                this.version = result.version
                this.text = result.text
                this.url = result.url
                this.blocking = result.blocking
                if (result.hasUpdate) {
                    Hilog.info(0, "CjTelegram", "[UpdateInfoPage] Update available: ${result.version}")
                }
            }
        }
    }

    private func handleOpenStore(): Unit {
        let storeUrl = if (this.url.size > 0) { this.url } else { "https://t.me/telegram" }
        match (getGlobalAbilityContext()) {
            case Some(ctx) =>
                try {
                    let want = Want(action: "ohos.want.action.viewData", uri: storeUrl)
                    ctx.startAbility(want)
                    Hilog.info(0, "CjTelegram", "[UpdateInfoPage] Opened store: ${storeUrl}")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[UpdateInfoPage] openUrl failed: ${e}")
                }
            case None =>
                Hilog.info(0, "CjTelegram", "[UpdateInfoPage] No context for openUrl")
        }
    }

    private func handleSkip(): Unit {
        if (!this.blocking) {
            this.pageStack.pop()
        }
    }

    private func getVersionTitle(): String {
        if (this.version.size > 0) {
            return "Version " + this.version
        }
        return "Update Available"
    }

    public func build() {
        NavDestination() {
            Column {
                Row {
                    Text("← Back")
                        .fontSize(17)
                        .fontColor(0x317AFF)
                        .onClick({ _evt =>
                            if (!this.blocking) {
                                this.pageStack.pop()
                            }
                        })
                    Blank().layoutWeight(1)
                    Text("Update")
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0x000000)
                    Blank().layoutWeight(1)
                    if (!this.blocking) {
                        Text("Skip")
                            .fontSize(17)
                            .fontColor(0x317AFF)
                            .onClick({ _evt => this.handleSkip() })
                    }
                }
                .width(100.percent)
                .height(56)
                .padding(left: 16, right: 16)
                .backgroundColor(0xF7F7F7)
                .alignItems(VerticalAlign.Center)

                Divider().color(0xE5E5EA).strokeWidth(0.5)

                if (this.isLoading) {
                    Column {
                        LoadingProgress().width(32).height(32).color(0x317AFF)
                        Text("Checking for updates...").fontSize(14).fontColor(0x999999).margin(top: 8)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                } else if (this.hasUpdate) {
                    Scroll {
                        Column {
                            Row {
                                Column {
                                    Text("📦")
                                        .fontSize(28)
                                }
                                .width(62)
                                .height(62)
                                .borderRadius(12)
                                .backgroundColor(0x34C759)
                                .justifyContent(FlexAlign.Center)
                                .alignItems(HorizontalAlign.Center)
                                .margin(right: 16)

                                Column {
                                    Text(this.getVersionTitle())
                                        .fontSize(17)
                                        .fontWeight(FontWeight.Bold)
                                        .fontColor(0x000000)
                                    if (this.text.size > 0) {
                                        Text(this.text)
                                            .fontSize(15)
                                            .fontColor(0x8E8E93)
                                            .maxLines(10)
                                            .textOverflow(TextOverflow.Ellipsis)
                                            .margin(top: 4)
                                    }
                                }
                                .layoutWeight(1)
                                .alignItems(HorizontalAlign.Start)
                            }
                            .width(100.percent)
                            .padding(16)
                            .alignItems(VerticalAlign.Center)

                            Button(if (this.blocking) { "Update" } else { "Update" })
                                .width(100.percent)
                                .height(50)
                                .fontSize(17)
                                .fontWeight(FontWeight.Medium)
                                .fontColor(0xFFFFFF)
                                .backgroundColor(0x317AFF)
                                .borderRadius(10)
                                .margin(left: 16, right: 16, top: 20, bottom: 20)
                                .onClick({ _evt => this.handleOpenStore() })
                        }
                        .width(100.percent)
                    }
                    .layoutWeight(1)
                    .scrollBar(BarState.Off)
                } else {
                    Column {
                        Text("✓")
                            .fontSize(48)
                            .fontColor(0x34C759)
                        Text("You're up to date")
                            .fontSize(17)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(0x000000)
                            .margin(top: 12)
                        Text("No updates available")
                            .fontSize(15)
                            .fontColor(0x8E8E93)
                            .margin(top: 4)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                }
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)
        }
    }
}
