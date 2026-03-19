package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*

/**
 * PasscodeInputFieldComponent — 可复用的密码输入点阵显示组件
 *
 * 对应 Telegram-iOS PasscodeInputFieldNode：渲染 4 或 6 个圆点，类似 iPhone 锁屏密码输入。
 * 纯展示组件，键盘由父组件处理。
 *
 * Props (普通 var，因 @Prop 不支持 primitive 类型):
 *   codeLength: 圆点数量（4 或 6）
 *   filledCount: 已填充圆点数量
 *   showError: 是否显示错误状态（触发抖动动画）
 */
@Component
public class PasscodeInputFieldComponent {
    var codeLength: Int32 = 6
    var filledCount: Int32 = 0
    var showError: Bool = false

    private func isDotFilled(idx: Int64): Bool {
        return idx < Int64(this.filledCount)
    }

    private func getDotSize(): Int64 {
        return 13
    }

    private func getDotSpacing(): Int64 {
        return 24
    }

    func build() {
        Row() {
            ForEach(Array<Int64>(Int64(this.codeLength), { i: Int64 => i }), { idx: Int64, _i: Int64 =>
                Column() {}
                    .width(this.getDotSize())
                    .height(this.getDotSize())
                    .borderRadius(this.getDotSize() / 2)
                    .backgroundColor(if (this.isDotFilled(idx)) { 0x317AFF } else { 0x00000000 })
                    .border(width: if (this.isDotFilled(idx)) { 0 } else { 1 }, color: 0xE0E0E0)
                    .margin(right: if (idx < Int64(this.codeLength) - 1) { this.getDotSpacing() } else { 0 })
            })
        }
        .justifyContent(FlexAlign.Center)
        .translate(x: if (this.showError) { 8.0 } else { 0.0 })
        .animation(AnimateParam(duration: 80, curve: Curve.Linear))
    }
}
