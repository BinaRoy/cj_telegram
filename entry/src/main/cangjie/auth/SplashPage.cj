package ohos_app_cangjie_entry.auth

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import ohos_app_cangjie_entry.viewmodels.*

/**
 * 启动欢迎页面（RMIntro 增强版）
 *
 * Phase 7: MTProto 集成 + RMIN 引导动画
 *
 * 功能：
 * - 动画 Logo（缩放/淡入）
 * - 引导轮播（Fast / Secure / Free）
 * - 页面指示点
 * - "Start Messaging" 按钮
 * - Bot 对话测试入口
 * - 显示 MTProto 连接状态
 */
@Component
public class SplashPage {
    // 导航栈
    @Prop var pageStack: NavPathStack

    // 从 EntryView 消费认证状态
    @Consume var tdAuthState: String

    // 从 EntryView 消费错误信息
    @Consume var authError: String

    // Logo 动画状态
    @State var logoScale: Float64 = 0.7
    @State var logoOpacity: Float64 = 0.5
    // 轮播当前页
    @State var slideIndex: Int64 = 0

    private let swiperController = SwiperController()

    protected override func aboutToAppear(): Unit {
        this.logoScale = 1.0
        this.logoOpacity = 1.0
    }

    private func getSlideTitle(idx: Int64): String {
        match (idx) {
            case 0 => "Fast"
            case 1 => "Secure"
            case 2 => "Free"
            case _ => "Telegram"
        }
    }

    private func getSlideSubtitle(idx: Int64): String {
        match (idx) {
            case 0 => "Lightning-fast messaging"
            case 1 => "End-to-end encrypted"
            case 2 => "Free forever"
            case _ => ""
        }
    }

    private func getSlideIcon(idx: Int64): String {
        match (idx) {
            case 0 => "⚡"
            case 1 => "🔒"
            case 2 => "🆓"
            case _ => "✈"
        }
    }

    func build() {
        NavDestination() {
            Column {
                // 动画 Logo 区域
                Column {
                    Column {
                        Text("✈")
                            .fontSize(60)
                    }
                    .width(120)
                    .height(120)
                    .borderRadius(60)
                    .backgroundColor(0x317AFF)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .scale(x: Float32(this.logoScale), y: Float32(this.logoScale))
                    .opacity(this.logoOpacity)
                    .animation(AnimateParam(duration: 400, curve: Curve.Smooth))
                    .margin(bottom: 24)

                    Text("Telegram")
                        .fontSize(32)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0x000000)
                        .margin(bottom: 20)
                }
                .layoutWeight(0)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)

                // 引导轮播（Fast / Secure / Free）
                Swiper(controller: this.swiperController) {
                    ForEach(Array<Int64>(3, { i: Int64 => i }), { idx: Int64, _i: Int64 =>
                        Column {
                            Text(this.getSlideIcon(idx))
                                .fontSize(48)
                                .margin(bottom: 16)
                            Text(this.getSlideTitle(idx))
                                .fontSize(20)
                                .fontWeight(FontWeight.Medium)
                                .fontColor(0x000000)
                                .margin(bottom: 8)
                            Text(this.getSlideSubtitle(idx))
                                .fontSize(14)
                                .fontColor(0x666666)
                        }
                        .width(100.percent)
                        .justifyContent(FlexAlign.Center)
                        .alignItems(HorizontalAlign.Center)
                        .padding(top: 16, bottom: 16)
                    })
                }
                .indicator(true)
                .loop(false)
                .index(UInt32(0))
                .onChange({ index: Int32 =>
                    this.slideIndex = Int64(index)
                })
                .width(100.percent)
                .height(140)
                .layoutWeight(1)

                // MTProto 状态提示
                if (this.tdAuthState == "initializing") {
                    Row {
                        LoadingProgress()
                            .width(16)
                            .height(16)
                            .color(0x999999)
                        Text("正在连接 Telegram 服务器...")
                            .fontSize(12)
                            .fontColor(0x999999)
                            .margin(left: 8)
                    }
                    .margin(bottom: 12)
                } else if (this.tdAuthState == AUTH_STATE_WAIT_PHONE) {
                    Text("✓ 服务器已连接")
                        .fontSize(12)
                        .fontColor(0x28A745)
                        .margin(bottom: 12)
                }

                // 错误信息
                if (this.authError.size > 0) {
                    Text(this.authError)
                        .fontSize(12)
                        .fontColor(0xFF3B30)
                        .margin(bottom: 12)
                        .padding(left: 24, right: 24)
                }

                // 底部按钮
                Column {
                    Button("Log in by QR Code")
                        .width(100.percent)
                        .height(44)
                        .margin(left: 24, right: 24, bottom: 12)
                        .borderRadius(22)
                        .backgroundColor(0xF0F0F0)
                        .fontColor(0x333333)
                        .fontSize(15)
                        .enabled(this.tdAuthState == AUTH_STATE_WAIT_PHONE)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("QrLoginPage", "")
                        })

                    Button("Scan QR Code")
                        .width(100.percent)
                        .height(44)
                        .margin(left: 24, right: 24, bottom: 12)
                        .borderRadius(22)
                        .backgroundColor(0xF0F0F0)
                        .fontColor(0x333333)
                        .fontSize(15)
                        .enabled(this.tdAuthState == AUTH_STATE_WAIT_PHONE)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("QrScannerPage", "")
                        })

                    Button("🤖 Bot 对话测试")
                        .width(100.percent)
                        .height(44)
                        .margin(left: 24, right: 24, bottom: 12)
                        .borderRadius(22)
                        .backgroundColor(0xF0F0F0)
                        .fontColor(0x333333)
                        .fontSize(15)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("BotTestPage", "")
                        })

                    Button("Start Messaging")
                        .width(100.percent)
                        .height(48)
                        .margin(left: 24, right: 24, bottom: 40)
                        .borderRadius(24)
                        .backgroundColor(if (this.tdAuthState == AUTH_STATE_WAIT_PHONE) { 0x317AFF } else { 0xCCCCCC })
                        .fontColor(0xFFFFFF)
                        .fontSize(16)
                        .enabled(this.tdAuthState == AUTH_STATE_WAIT_PHONE)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("PhoneInputPage", "")
                        })
                }
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xFFFFFF)
        }
        .hideTitleBar(true)
    }
}
