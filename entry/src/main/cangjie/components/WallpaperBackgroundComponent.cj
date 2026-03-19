package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*

/**
 * WallpaperBackgroundComponent — 壁纸背景组件
 *
 * 对应 iOS WallpaperBackgroundNode 的渲染部分。
 * 在聊天消息列表背后显示壁纸（图片或默认纯色）。
 *
 * 父组件通过 WallpaperBackgroundService 获取验证后的 URI 并传入。
 * 注意: @Prop 不支持 primitive 类型，使用普通 var。
 */
@Component
public class WallpaperBackgroundComponent {
    public var imageUri: String = ""
    public var fallbackColor: UInt32 = 0xE8E6DF

    public func build() {
        Stack {
            if (this.imageUri.size > 0) {
                Image(this.imageUri)
                    .width(100.percent)
                    .height(100.percent)
                    .objectFit(ImageFit.Cover)
            } else {
                Column {}
                    .width(100.percent)
                    .height(100.percent)
                    .backgroundColor(this.fallbackColor)
            }
        }
        .width(100.percent)
        .height(100.percent)
    }
}
