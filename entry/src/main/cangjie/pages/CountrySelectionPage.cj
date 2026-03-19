package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.utils.*

/**
 * 国家选择页面 — 全屏可搜索、按 A-Z 分组的国家列表
 *
 * 对应 iOS AuthorizationSequenceCountrySelectionController
 * 功能：搜索、字母分区、国旗+国家名+拨号代码、点击选择后返回 PhoneInputPage
 */
@Component
public class CountrySelectionPage {
    @Prop var pageStack: NavPathStack
    @Consume var countryCode: String
    @Consume var countryName: String
    @State var countrySearchText: String = ""

    private func getDisplayItems(): ArrayList<CountryDisplayItem> {
        let indices = searchCountries(this.countrySearchText)
        let sections = buildCountrySections(indices)
        return flattenCountrySections(sections)
    }

    private func getCountryName(idx: Int64): String {
        let countries = getCountryList()
        if (idx >= 0 && idx < Int64(countries.size)) { return countries[idx][0] }
        return ""
    }

    private func getCountryDialCode(idx: Int64): String {
        let countries = getCountryList()
        if (idx >= 0 && idx < Int64(countries.size)) { return countries[idx][1] }
        return ""
    }

    private func getCountryFlag(idx: Int64): String {
        let countries = getCountryList()
        if (idx >= 0 && idx < Int64(countries.size)) { return countries[idx][2] }
        return ""
    }

    private func selectCountry(idx: Int64): Unit {
        let countries = getCountryList()
        if (idx >= 0 && idx < Int64(countries.size)) {
            this.countryCode = countries[idx][1]
            this.countryName = countries[idx][0]
            Hilog.info(0, "CjTelegram", "[CountrySelectionPage] Selected: ${countries[idx][0]} ${countries[idx][1]}")
            this.pageStack.pop()
        }
    }

    @Builder
    func countryRow(item: CountryDisplayItem) {
        if (item.isSection) {
            ListItem() {
                Text(item.sectionLetter)
                    .fontSize(13)
                    .fontColor(0x8E8E93)
                    .fontWeight(FontWeight.Medium)
                    .width(100.percent)
                    .height(28)
                    .padding(left: 16, top: 8)
            }
            .height(36)
        } else {
            ListItem() {
                Row {
                    Text(this.getCountryFlag(item.countryIndex))
                        .fontSize(22)
                        .margin(right: 10)
                    Text(this.getCountryName(item.countryIndex))
                        .fontSize(16)
                        .fontColor(0x000000)
                        .layoutWeight(1)
                    Text(this.getCountryDialCode(item.countryIndex))
                        .fontSize(16)
                        .fontColor(0x999999)
                }
                .width(100.percent)
                .height(48)
                .padding(left: 16, right: 16)
                .alignItems(VerticalAlign.Center)
                .onClick({ evt =>
                    this.selectCountry(item.countryIndex)
                })
            }
            .height(48)
        }
    }

    public func build() {
        NavDestination() {
            Column {
                Row {
                    Text("Cancel")
                        .fontSize(17)
                        .fontColor(0x0088CC)
                        .onClick({ evt =>
                            this.pageStack.pop()
                        })
                    Blank()
                    Text("Choose Country")
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                    Blank()
                    Row {}.width(50)
                }
                .width(100.percent)
                .height(50)
                .padding(left: 16, right: 16)
                .alignItems(VerticalAlign.Center)

                TextInput(placeholder: "Search")
                    .fontSize(16)
                    .width(100.percent)
                    .height(40)
                    .padding(left: 16, right: 16)
                    .margin(left: 16, right: 16, bottom: 8)
                    .backgroundColor(0xE8E8E8)
                    .borderRadius(10)
                    .onChange({ value: String =>
                        this.countrySearchText = value
                    })

                Divider().color(0xE5E5EA).strokeWidth(1)

                List() {
                    ForEach(this.getDisplayItems(), { item: CountryDisplayItem, _idx: Int64 =>
                        this.countryRow(item)
                    })
                }
                .width(100.percent)
                .layoutWeight(1)
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)
        }
        .hideTitleBar(false)
        .title("Country")
    }
}
