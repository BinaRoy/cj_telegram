package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import ohos_app_cangjie_entry.services.{getPremiumService, PremiumPromoResult}
import std.collection.ArrayList

/**
 * Premium 介绍子页面组件
 *
 * 展示 Premium 功能列表和订阅选项的详细内容
 * 供 PremiumPage 或其他页面嵌入使用
 */
@Component
public class PremiumIntroScreenContentComponent {
    @State var statusText: String = ""
    @State var features: Array<String> = Array<String>(0, repeat: "")
    @State var isLoading: Bool = true

    public var onSubscribeClick: () -> Unit = { => }
    public var onClose: () -> Unit = { => }

    public func aboutToAppear(): Unit {
        let _ = spawn { this.loadContent() }
    }

    private func loadContent(): Unit {
        let result = getPremiumService().getPremiumPromo()
        launch {
            this.isLoading = false
            if (result.parseOk) {
                this.statusText = result.statusText
                this.features = this.extractFeatures(result)
            } else {
                let list = ArrayList<String>()
                list.add("Large file uploads")
                list.add("Unlimited favorites")
                list.add("Voice-to-text")
                list.add("Premium badges")
                this.features = Array<String>(list.size, { i: Int64 => list[i] })
            }
        }
    }

    private func extractFeatures(result: PremiumPromoResult): Array<String> {
        if (result.videoSections.size > 0) {
            return Array<String>(result.videoSections.size, { i: Int64 => result.videoSections[i] })
        }
        let list = ArrayList<String>()
        list.add("Large file uploads")
        list.add("Unlimited favorites")
        list.add("Voice-to-text")
        list.add("Premium badges")
        return Array<String>(list.size, { i: Int64 => list[i] })
    }

    public func build() {
        Column {
            if (this.isLoading) {
                Text("Loading...")
                    .fontSize(15)
                    .fontColor(0x8E8E93)
                    .padding(24)
            } else {
                if (this.statusText.size > 0) {
                    Text(this.statusText)
                        .fontSize(15)
                        .fontColor(0x8E8E93)
                        .margin(bottom: 16)
                }
                ForEach(this.features, { item: String, _idx: Int64 =>
                    Row {
                        Text("✓")
                            .fontSize(14)
                            .fontColor(0x34C759)
                            .margin(right: 8)
                        Text(item)
                            .fontSize(15)
                            .fontColor(0x000000)
                            .layoutWeight(1)
                    }
                    .width(100.percent)
                    .padding(top: 6, bottom: 6)
                })
                Button("Subscribe")
                    .fontSize(16)
                    .fontColor(0xFFFFFF)
                    .backgroundColor(0x007AFF)
                    .borderRadius(8)
                    .margin(top: 20)
                    .onClick({ evt =>
                        this.onSubscribeClick()
                    })
            }
        }
        .width(100.percent)
        .padding(16)
    }
}
