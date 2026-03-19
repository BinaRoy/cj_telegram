package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.{getPremiumService, getInAppPurchaseManagerService, PremiumPromoResult}
import ohos_app_cangjie_entry.viewmodels.InAppPurchaseManagerViewModel
import std.collection.ArrayList

/**
 * Premium 会员主页面
 *
 * 展示 Premium 功能列表、订阅价格、订阅按钮
 * 调用 PremiumService.getPremiumPromo 获取数据
 * 订阅按钮调用 InAppPurchaseManagerService
 */
@Component
public class PremiumPage {
    @Consume var pageStack: NavPathStack

    @State var statusText: String = ""
    @State var featureList: Array<String> = Array<String>(0, repeat: "")
    @State var periodOptions: Array<String> = Array<String>(0, repeat: "")
    @State var isLoading: Bool = true
    @State var loadError: String = ""
    @State var selectedOptionIndex: Int64 = 0

    private let iapViewModel: InAppPurchaseManagerViewModel = InAppPurchaseManagerViewModel()

    public func aboutToAppear(): Unit {
        let _ = spawn { this.loadPremiumData() }
    }

    private func loadPremiumData(): Unit {
        let svc = getPremiumService()
        let result = svc.getPremiumPromo()
        launch {
            this.isLoading = false
            if (result.parseOk) {
                this.statusText = result.statusText
                this.featureList = this.buildFeatureList(result)
                this.periodOptions = this.buildPeriodOptions(result)
                if (result.periodOptions.size > 0) {
                    this.selectedOptionIndex = 0
                }
            } else {
                this.loadError = "load_failed"
                this.featureList = this.getDefaultFeatures()
            }
        }
    }

    private func buildFeatureList(result: PremiumPromoResult): Array<String> {
        if (result.videoSections.size > 0) {
            let arr = Array<String>(result.videoSections.size, { i: Int64 => result.videoSections[i] })
            return arr
        }
        return this.getDefaultFeatures()
    }

    private func getDefaultFeatures(): Array<String> {
        let items = ArrayList<String>()
        items.add("Large file uploads")
        items.add("Unlimited favorites")
        items.add("More stickers")
        items.add("Voice-to-text")
        items.add("Faster downloads")
        items.add("Premium badges")
        return Array<String>(items.size, { i: Int64 => items[i] })
    }

    private func buildPeriodOptions(result: PremiumPromoResult): Array<String> {
        let list = ArrayList<String>()
        for (opt in result.periodOptions) {
            let amountStr = "${opt.months} months - ${opt.currency} ${opt.amount / 100}"
            list.add(amountStr)
        }
        if (list.isEmpty()) {
            list.add("1 month - USD 5")
            list.add("12 months - USD 50")
        }
        return Array<String>(list.size, { i: Int64 => list[i] })
    }

    private func onSubscribeClick(): Unit {
        this.iapViewModel.ensureProductIdsLoaded()
        let productIds = this.iapViewModel.getAvailableProductIds()
        if (productIds.isEmpty()) {
            Hilog.info(0, "CjTelegram", "[PremiumPage] No products")
            return
        }
        let productId = productIds[0]
        Hilog.info(0, "CjTelegram", "[PremiumPage] Subscribe: ${productId}")
        let _ = spawn {
            let receipt = Array<Byte>(1, repeat: 0)
            this.iapViewModel.sendReceipt(receipt, "subscription")
            launch {
                this.pageStack.pop()
            }
        }
    }

    private func onRestoreClick(): Unit {
        let _ = spawn {
            let receipt = Array<Byte>(1, repeat: 0)
            this.iapViewModel.restorePurchases(receipt)
        }
    }

    public func build() {
        Column {
            if (this.isLoading) {
                Text("Loading...")
                    .fontSize(17)
                    .fontColor(0x8E8E93)
                    .layoutWeight(1)
                    .width(100.percent)
                    .textAlign(TextAlign.Center)
            } else {
                Scroll {
                    Column {
                        Text("Telegram Premium")
                            .fontSize(25)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0x000000)
                            .margin(top: 24, bottom: 8)

                        if (this.statusText.size > 0) {
                            Text(this.statusText)
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                                .margin(bottom: 20)
                        }

                        Text("Features")
                            .fontSize(17)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0x000000)
                            .margin(bottom: 12)

                        ForEach(this.featureList, { item: String, idx: Int64 =>
                            Row {
                                Text("✓")
                                    .fontSize(16)
                                    .fontColor(0x34C759)
                                    .margin(right: 12)
                                Text(item)
                                    .fontSize(16)
                                    .fontColor(0x000000)
                                    .layoutWeight(1)
                            }
                            .width(100.percent)
                            .padding(left: 16, right: 16, top: 8, bottom: 8)
                        })

                        Text("Subscription options")
                            .fontSize(17)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0x000000)
                            .margin(top: 24, bottom: 12)

                        ForEach(this.periodOptions, { item: String, idx: Int64 =>
                            Row {
                                Text(item)
                                    .fontSize(16)
                                    .fontColor(0x000000)
                                    .layoutWeight(1)
                                if (idx == this.selectedOptionIndex) {
                                    Text("●")
                                        .fontSize(16)
                                        .fontColor(0x007AFF)
                                }
                            }
                            .width(100.percent)
                            .padding(left: 16, right: 16, top: 12, bottom: 12)
                            .backgroundColor(0xF2F2F7)
                            .borderRadius(8)
                            .margin(left: 16, right: 16, bottom: 8)
                            .onClick({ evt =>
                                this.selectedOptionIndex = idx
                            })
                        })

                        Button("Subscribe")
                            .width(100.percent)
                            .height(50)
                            .fontSize(17)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0xFFFFFF)
                            .backgroundColor(0x007AFF)
                            .borderRadius(10)
                            .margin(top: 24, left: 16, right: 16)
                            .onClick({ evt =>
                                this.onSubscribeClick()
                            })

                        Button("Restore purchases")
                            .width(100.percent)
                            .height(44)
                            .fontSize(15)
                            .fontColor(0x007AFF)
                            .backgroundColor(0x00000000)
                            .margin(top: 12)
                            .onClick({ evt =>
                                this.onRestoreClick()
                            })

                        Row { }
                            .height(40)
                    }
                    .width(100.percent)
                }
                .layoutWeight(1)
                .scrollBar(BarState.Off)
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xFFFFFF)
    }
}
