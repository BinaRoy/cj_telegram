package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import ohos_app_cangjie_entry.utils.*

/**
 * 可复用的电话输入组件
 *
 * 对应 iOS PhoneInputNode — 国家代码选择器 + 手机号输入框
 * 数据源来自 utils/CountryData.cj，格式化来自 utils/PhoneNumberFormatter.cj
 *
 * - 国家按钮点击 → onCountryTap() 由父页面处理导航
 * - 手机号输入时自动格式化（如 +86 138 0000 0000）
 */
@Component
public class PhoneInputComponent {
    // 注意: @Prop 不支持 primitive 类型，使用普通 var（参考 Avatar.cj）
    var countryCode: String = "+86"
    var countryName: String = "China"
    var phoneNumber: String = ""

    public var onCountryCodeChanged: (String) -> Unit = { _: String => }
    public var onPhoneNumberChanged: (String) -> Unit = { _: String => }
    public var onCountryTap: () -> Unit = { => }

    func build() {
        Row {
            // 国家按钮（国旗 + 国家名 + 代码 + 下拉箭头）
            Row {
                Text(this.getCountryFlag())
                    .fontSize(20)
                    .margin(right: 8)
                Column {
                    Text(this.countryName)
                        .fontSize(16)
                        .fontColor(0x000000)
                    Text(this.countryCode)
                        .fontSize(14)
                        .fontColor(0x999999)
                        .margin(top: 2)
                }
                .alignItems(HorizontalAlign.Start)
                Blank()
                Text("▼")
                    .fontSize(14)
                    .fontColor(0x999999)
            }
            .height(56)
            .padding(left: 16, right: 16)
            .backgroundColor(0xF5F5F5)
            .borderRadius(12)
            .margin(right: 12)
            .onClick({ evt =>
                this.onCountryTap()
            })

            // 手机号输入
            Row {
                Text(this.countryCode)
                    .fontSize(18)
                    .fontColor(0x317AFF)
                    .fontWeight(FontWeight.Medium)
                    .margin(right: 8)
                TextInput(text: this.phoneNumber, placeholder: "Phone Number")
                    .fontSize(18)
                    .layoutWeight(1)
                    .onChange({ value: String =>
                        let formatted = interactiveFormat(this.countryCode, value)
                        this.onPhoneNumberChanged(formatted)
                    })
            }
            .layoutWeight(1)
            .padding(left: 12, right: 12)
        }
        .width(100.percent)
        .padding(left: 16, right: 16)
    }

    private func getCountryFlag(): String {
        return getEmojiByCode(this.countryCode)
    }
}
