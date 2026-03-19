package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import kit.PerformanceAnalysisKit.Hilog
import ohos.arkui.state_macro_manage.*

/**
 * Avatar — 通用头像组件 (Phase L2)
 * 
 * 对应 TelegramHarmony Avatar.ets (88 行)
 * 
 * 功能:
 * - 有真实头像时显示圆形图片 (file:// URI)
 * - 无头像时显示彩色文字缩写 (首字母)
 * - 可选的在线状态绿点指示器
 */
@Component
public class Avatar {
    // 注意: @Prop 不支持 primitive 类型，使用普通 var
    // 注意: 所有尺寸使用 Int64 以兼容 Length 接口
    var avatarUrl: String = ""
    var displayName: String = ""
    var avatarSize: Int64 = 50
    var avatarColor: Int64 = 0xFF5733
    var isOnline: Bool = false
    var showOnlineIndicator: Bool = false

    @State var imageLoadFailed: Bool = false

    func getInitials(): String {
        if (this.displayName.size == 0) { return "?" }
        let runes = this.displayName.toRuneArray()
        return String(runes[0]).toAsciiUpper()
    }

    private func shouldShowImage(): Bool {
        let hasUrl = this.avatarUrl.size > 0
        let result = hasUrl && !this.imageLoadFailed
        Hilog.info(0, "CjTelegram", "[AVT] show: hasUrl=${hasUrl} failed=${this.imageLoadFailed} result=${result} name=${this.displayName}")
        return result
    }

    func build() {
        Stack(alignContent: Alignment.BottomEnd) {
            if (this.shouldShowImage()) {
                Image(this.avatarUrl)
                    .width(this.avatarSize)
                    .height(this.avatarSize)
                    .borderRadius(this.avatarSize / 2)
                    .objectFit(ImageFit.Cover)
                    .onError({ _err: ImageError =>
                        Hilog.info(0, "CjTelegram", "[AVT] onError name=${this.displayName} url=${this.avatarUrl}")
                        this.imageLoadFailed = true
                    })
            } else {
                Column {
                    Text(this.getInitials())
                        .fontSize(this.avatarSize * 4 / 10)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(0xFFFFFF)
                }
                .width(this.avatarSize)
                .height(this.avatarSize)
                .borderRadius(this.avatarSize / 2)
                .backgroundColor(this.avatarColor)
                .justifyContent(FlexAlign.Center)
            }

            if (this.showOnlineIndicator && this.isOnline) {
                Column {}
                    .width(this.avatarSize * 26 / 100)
                    .height(this.avatarSize * 26 / 100)
                    .borderRadius(this.avatarSize * 13 / 100)
                    .backgroundColor(0xFF4CD964)
                    .border(width: 2, color: 0xFFFFFFFF)
            }
        }
        .width(this.avatarSize)
        .height(this.avatarSize)
    }
}
