package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.getTelegramCoreSettingsService

/**
 * Power Saving Settings — Reduce animations and background activity
 * 
 * iOS reference: EnergySavingSettingsScreen.swift
 */
@Component
public class PowerSavingSettingsPage {
    @Consume var pageStack: NavPathStack
    @State var powerSavingOn: Bool = false

    protected override func aboutToAppear(): Unit {
        let svc = getTelegramCoreSettingsService()
        this.powerSavingOn = svc.getPowerSaving()
    }

    private func savePowerSaving(value: Bool): Unit {
        let svc = getTelegramCoreSettingsService()
        svc.savePowerSaving(value)
        this.powerSavingOn = value
        Hilog.info(0, "CjTelegram", "[PowerSaving] enabled=${value}")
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
                Text("Power Saving")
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
                    Text("POWER SAVING")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 16, bottom: 8)
                        .width(100.percent)

                    Column {
                        Row {
                            Text("Enable Power Saving")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.powerSavingOn)
                                .selectedColor(0x34C759)
                                .onChange({ value: Bool =>
                                    this.savePowerSaving(value)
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
