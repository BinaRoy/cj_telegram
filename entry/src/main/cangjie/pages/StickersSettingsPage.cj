package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*

/**
 * Stickers and Emoji Settings — Sticker packs management
 * 
 * iOS reference: InstalledStickerPacksController.swift, FeaturedStickerPacksController.swift
 */
@Component
public class StickersSettingsPage {
    @Consume var pageStack: NavPathStack

    public func build() {
        NavDestination() {
        Column {
            Row {
                Text("← Back")
                    .fontSize(16)
                    .fontColor(0x317AFF)
                    .onClick({ evt => this.pageStack.pop() })
                Blank().layoutWeight(1)
                Text("Stickers and Emoji")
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
                    Text("STICKERS")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 16, bottom: 8)
                        .width(100.percent)

                    Column {
                        Row {
                            Text("😀")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("Sticker packs management coming soon")
                                .fontSize(17)
                                .fontColor(0x8E8E93)
                                .layoutWeight(1)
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
