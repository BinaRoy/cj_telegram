package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.services.{getDebugSettingsService, DcStatusEntry}
import ohos_app_cangjie_entry.core.storage.getAuthStorage

/**
 * Debug Settings Page — developer debug screen
 *
 * Shows MTProto state, DC info, session info, USE_TEST_DC toggle,
 * clear auth, export logs, known DCs list.
 *
 * iOS sources: DebugController.swift, DebugAccountsController.swift
 */
@Component
public class DebugSettingsPage {
    @Consume var pageStack: NavPathStack
    @Consume var isLoggedIn: Bool

    @State var currentDcId: Int64 = -1
    @State var isConnected: Bool = false
    @State var hasAuthKey: Bool = false
    @State var authKeyState: String = ""
    @State var authKeyIdHex: String = "-"
    @State var useTestDc: Bool = false
    @State var userId: String = "-"
    @State var userPhone: String = "-"
    @State var dcList: ArrayList<DcStatusEntry> = ArrayList<DcStatusEntry>()
    @State var logContent: String = ""
    @State var showLogExport: Bool = false
    @State var showClearConfirm: Bool = false
    @State var toastMessage: String = ""
    @State var showToast: Bool = false

    protected override func aboutToAppear(): Unit {
        this.refreshState()
    }

    private func refreshState(): Unit {
        let svc = getDebugSettingsService()
        this.currentDcId = svc.getCurrentDcId()
        this.isConnected = svc.isTransportConnected()
        this.hasAuthKey = svc.hasAuthKey()
        this.authKeyState = svc.getAuthKeyStateString()
        this.authKeyIdHex = svc.getAuthKeyIdHex()
        this.useTestDc = svc.isUseTestDc()
        let (uid, ph) = svc.getSessionInfo()
        this.userId = uid
        this.userPhone = ph
        this.dcList = svc.getKnownDcs()
    }

    private func onToggleTestDc(value: Bool): Unit {
        getDebugSettingsService().setUseTestDc(value)
        this.useTestDc = value
        this.showToastMsg("Restart app for USE_TEST_DC to take effect")
    }

    private func onClearAuth(): Unit {
        this.showClearConfirm = true
    }

    private func doClearAuth(): Unit {
        this.showClearConfirm = false
        getDebugSettingsService().clearAuthData()
        launch { this.isLoggedIn = false }
    }

    private func onExportLogs(): Unit {
        let svc = getDebugSettingsService()
        this.logContent = svc.exportLogs()
        this.showLogExport = true
    }

    private func onClearLogs(): Unit {
        getDebugSettingsService().clearLogs()
        this.refreshState()
        this.showToastMsg("Logs cleared")
    }

    private func showToastMsg(msg: String): Unit {
        this.toastMessage = msg
        this.showToast = true
        let _ = spawn {
            sleep(Duration.second * 2)
            launch { this.showToast = false }
        }
    }

    public func build() {
        NavDestination() {
            Column {
                Row {
                    Text("←")
                        .fontSize(20)
                        .fontColor(0x007AFF)
                        .onClick({ evt => this.pageStack.pop() })
                    Blank().layoutWeight(1)
                    Text("Debug Settings")
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0x000000)
                    Blank().layoutWeight(1)
                    Row { }.width(40)
                }
                .width(100.percent)
                .height(56)
                .padding(left: 16, right: 16)
                .backgroundColor(0xFFFFFF)
                .alignItems(VerticalAlign.Center)

                Scroll {
                    Column {
                        this.buildConnectionSection()
                        this.buildSessionSection()
                        this.buildTestDcSection()
                        this.buildActionsSection()
                        this.buildDcListSection()
                    }
                }
                .layoutWeight(1)
                .backgroundColor(0xF2F2F7)
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xF2F2F7)

            if (this.showLogExport) {
                this.buildLogExportOverlay()
            }

            if (this.showClearConfirm) {
                this.buildClearConfirmOverlay()
            }

            if (this.showToast) {
                Text(this.toastMessage)
                    .fontSize(14)
                    .fontColor(0xFFFFFF)
                    .backgroundColor(0xCC333333)
                    .padding(left: 16, right: 16, top: 8, bottom: 8)
                    .borderRadius(8)
                    .position(x: 0, y: 0)
                    .margin(top: 600)
                    .width(100.percent)
                    .textAlign(TextAlign.Center)
            }
        }
        .hideTitleBar(true)
    }

    @Builder
    func buildConnectionSection() {
        Text("CONNECTION")
            .fontSize(13)
            .fontColor(0x8E8E93)
            .margin(left: 16, top: 16, bottom: 8)
            .width(100.percent)

        Column {
            Row {
                Text(if (this.isConnected) { "🟢" } else { "🔴" })
                    .fontSize(16)
                    .margin(right: 8)
                Text(if (this.isConnected) { "Connected" } else { "Not Connected" })
                    .fontSize(17)
                    .fontColor(if (this.isConnected) { 0x34C759 } else { 0xFF3B30 })
                    .layoutWeight(1)
            }
            .width(100.percent)
            .height(50)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)

            Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)

            Row {
                Text("DC ID")
                    .fontSize(17)
                    .fontColor(0x000000)
                    .layoutWeight(1)
                Text("${this.currentDcId}")
                    .fontSize(15)
                    .fontColor(0x8E8E93)
            }
            .width(100.percent)
            .height(50)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)

            Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)

            Row {
                Text("Auth Key")
                    .fontSize(17)
                    .fontColor(0x000000)
                    .layoutWeight(1)
                Text(if (this.hasAuthKey) { "Present" } else { "None" })
                    .fontSize(15)
                    .fontColor(if (this.hasAuthKey) { 0x34C759 } else { 0xFF3B30 })
            }
            .width(100.percent)
            .height(50)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)

            Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)

            Row {
                Text("Auth State")
                    .fontSize(17)
                    .fontColor(0x000000)
                    .layoutWeight(1)
                Text(this.authKeyState)
                    .fontSize(15)
                    .fontColor(0x8E8E93)
            }
            .width(100.percent)
            .height(50)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)

            Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)

            Row {
                Text("Auth Key ID")
                    .fontSize(17)
                    .fontColor(0x000000)
                    .layoutWeight(1)
                Text(this.authKeyIdHex)
                    .fontSize(12)
                    .fontColor(0x8E8E93)
            }
            .width(100.percent)
            .height(50)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)
        }
        .backgroundColor(0xFFFFFF)
        .borderRadius(12)
        .margin(left: 16, right: 16)
    }

    @Builder
    func buildSessionSection() {
        Text("SESSION")
            .fontSize(13)
            .fontColor(0x8E8E93)
            .margin(left: 16, top: 24, bottom: 8)
            .width(100.percent)

        Column {
            Row {
                Text("User ID")
                    .fontSize(17)
                    .fontColor(0x000000)
                    .layoutWeight(1)
                Text(this.userId)
                    .fontSize(15)
                    .fontColor(0x8E8E93)
            }
            .width(100.percent)
            .height(50)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)

            Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)

            Row {
                Text("Phone")
                    .fontSize(17)
                    .fontColor(0x000000)
                    .layoutWeight(1)
                Text(this.userPhone)
                    .fontSize(15)
                    .fontColor(0x8E8E93)
            }
            .width(100.percent)
            .height(50)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)
        }
        .backgroundColor(0xFFFFFF)
        .borderRadius(12)
        .margin(left: 16, right: 16)
    }

    @Builder
    func buildTestDcSection() {
        Text("TEST MODE")
            .fontSize(13)
            .fontColor(0x8E8E93)
            .margin(left: 16, top: 24, bottom: 8)
            .width(100.percent)

        Column {
            Row {
                Text("USE_TEST_DC")
                    .fontSize(17)
                    .fontColor(0x000000)
                    .layoutWeight(1)
                Toggle(ToggleType.Switch, isOn: this.useTestDc)
                    .onChange({ value: Bool =>
                        this.onToggleTestDc(value)
                    })
            }
            .width(100.percent)
            .height(50)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)
        }
        .backgroundColor(0xFFFFFF)
        .borderRadius(12)
        .margin(left: 16, right: 16)
    }

    @Builder
    func buildActionsSection() {
        Text("ACTIONS")
            .fontSize(13)
            .fontColor(0x8E8E93)
            .margin(left: 16, top: 24, bottom: 8)
            .width(100.percent)

        Column {
            Row {
                Text("Clear Auth Data")
                    .fontSize(17)
                    .fontColor(0xFF3B30)
                    .layoutWeight(1)
            }
            .width(100.percent)
            .height(50)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)
            .onClick({ evt => this.onClearAuth() })

            Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)

            Row {
                Text("Export Logs")
                    .fontSize(17)
                    .fontColor(0x007AFF)
                    .layoutWeight(1)
            }
            .width(100.percent)
            .height(50)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)
            .onClick({ evt => this.onExportLogs() })

            Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)

            Row {
                Text("Clear Logs")
                    .fontSize(17)
                    .fontColor(0x8E8E93)
                    .layoutWeight(1)
            }
            .width(100.percent)
            .height(50)
            .padding(left: 16, right: 16)
            .alignItems(VerticalAlign.Center)
            .onClick({ evt => this.onClearLogs() })
        }
        .backgroundColor(0xFFFFFF)
        .borderRadius(12)
        .margin(left: 16, right: 16)
    }

    @Builder
    func buildDcListSection() {
        Text("KNOWN DCs")
            .fontSize(13)
            .fontColor(0x8E8E93)
            .margin(left: 16, top: 24, bottom: 8)
            .width(100.percent)

        Column {
            ForEach(this.dcList.toArray(), { entry: DcStatusEntry, idx: Int64 =>
                Row {
                    Text("DC" + "${entry.dcId}")
                        .fontSize(15)
                        .fontColor(0x000000)
                        .width(50)
                    Text(entry.host + ":" + "${entry.port}")
                        .fontSize(14)
                        .fontColor(0x8E8E93)
                        .layoutWeight(1)
                    Text(if (entry.isTest) { "Test" } else { "Prod" })
                        .fontSize(12)
                        .fontColor(0x8E8E93)
                        .margin(right: 8)
                    Text(if (entry.isConnected) { "🟢" } else { "⚪" })
                        .fontSize(14)
                    Text(if (entry.hasAuthKey) { "🔑" } else { "" })
                        .fontSize(14)
                }
                .width(100.percent)
                .height(44)
                .padding(left: 16, right: 16)
                .alignItems(VerticalAlign.Center)
            })
        }
        .backgroundColor(0xFFFFFF)
        .borderRadius(12)
        .margin(left: 16, right: 16, bottom: 32)
    }

    @Builder
    func buildLogExportOverlay() {
        Column {
            Column { }
                .width(100.percent)
                .layoutWeight(1)
                .backgroundColor(0x66000000)
                .onClick({ evt =>
                    this.showLogExport = false
                })

            Column {
                Row {
                    Text("Exported Logs")
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .layoutWeight(1)
                    Text("✕")
                        .fontSize(20)
                        .fontColor(0x007AFF)
                        .onClick({ evt =>
                            this.showLogExport = false
                        })
                }
                .width(100.percent)
                .padding(left: 16, right: 16, top: 12, bottom: 8)

                Scroll {
                    Text(this.logContent)
                        .fontSize(12)
                        .fontColor(0x000000)
                        .width(100.percent)
                }
                .layoutWeight(1)
                .width(100.percent)
                .height(300)
                .backgroundColor(0xF5F5F5)
                .borderRadius(8)
                .margin(left: 16, right: 16, bottom: 16)
            }
            .width(100.percent)
            .height(400)
            .backgroundColor(0xFFFFFF)
            .borderRadius(14)
            .alignItems(HorizontalAlign.Start)
        }
        .width(100.percent)
        .height(100.percent)
        .justifyContent(FlexAlign.End)
        .position(x: 0, y: 0)
    }

    @Builder
    func buildClearConfirmOverlay() {
        Column {
            Column { }
                .width(100.percent)
                .layoutWeight(1)
                .backgroundColor(0x66000000)
                .onClick({ evt =>
                    this.showClearConfirm = false
                })

            Column {
                Text("Clear Auth Data?")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .margin(top: 20, bottom: 8)
                Text("This will log you out and clear all session data. Restart required.")
                    .fontSize(15)
                    .fontColor(0x8E8E93)
                    .margin(bottom: 20)

                Divider().color(0xE5E5EA).strokeWidth(1)

                Row {
                    Button("Cancel")
                        .layoutWeight(1)
                        .height(50)
                        .fontSize(17)
                        .fontColor(0x007AFF)
                        .backgroundColor(0x00000000)
                        .onClick({ evt =>
                            this.showClearConfirm = false
                        })

                    Divider()
                        .vertical(true)
                        .color(0xE5E5EA)
                        .strokeWidth(1)
                        .height(50)

                    Button("Clear")
                        .layoutWeight(1)
                        .height(50)
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0xFF3B30)
                        .backgroundColor(0x00000000)
                        .onClick({ evt =>
                            this.doClearAuth()
                        })
                }
            }
            .width(300)
            .backgroundColor(0xFFFFFF)
            .borderRadius(14)
            .alignItems(HorizontalAlign.Center)
            .margin(bottom: 200)
        }
        .width(100.percent)
        .height(100.percent)
        .justifyContent(FlexAlign.End)
        .alignItems(HorizontalAlign.Center)
        .position(x: 0, y: 0)
    }
}
