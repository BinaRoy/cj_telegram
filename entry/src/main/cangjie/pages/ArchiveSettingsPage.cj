package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.storage.getAuthStorage

/**
 * Archive Settings — Keep archived chats unmuted
 * 
 * iOS reference: ArchiveSettingsController.swift
 */
@Component
public class ArchiveSettingsPage {
    @Consume var pageStack: NavPathStack
    @State var keepUnmuted: Bool = false

    protected override func aboutToAppear(): Unit {
        let storage = getAuthStorage()
        this.keepUnmuted = storage.getArchiveKeepUnmuted()
    }

    private func saveKeepUnmuted(value: Bool): Unit {
        let storage = getAuthStorage()
        storage.saveArchiveKeepUnmuted(value)
        this.keepUnmuted = value
        Hilog.info(0, "CjTelegram", "[ArchiveSettings] keepUnmuted=${value}")
    }

    public func build() {
        NavDestination() {
        Column {
            Row {
                Text("← Back")
                    .fontSize(16)
                    .fontColor(0x317AFF)
                    .onClick({ evt => this.pageStack.pop() })
                Blank().layoutWeight(1)
                Text("Archive")
                    .fontSize(18)
                    .fontWeight(FontWeight.Bold)
                Blank().layoutWeight(1)
                Row { }.width(60)
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .backgroundColor(0xFFFFFF)
            .alignItems(VerticalAlign.Center)

            Scroll {
                Column {
                    Text("ARCHIVE SETTINGS")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 16, bottom: 8)
                        .width(100.percent)

                    Column {
                        Row {
                            Text("Keep Archived Chats Unmuted")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.keepUnmuted)
                                .selectedColor(0x34C759)
                                .onChange({ value: Bool =>
                                    this.saveKeepUnmuted(value)
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16)
                }
                .width(100.percent)
            }
            .layoutWeight(1)
            .backgroundColor(0xF2F2F7)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xF2F2F7)
        }
    }
}
