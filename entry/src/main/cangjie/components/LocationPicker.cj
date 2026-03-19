package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog

import ohos_app_cangjie_entry.services.{
    ensureLocationPermission,
    getCurrentDeviceLocation,
    formatCoordinates,
    LocationPermissionStatus,
    LocationResult
}

/**
 * LocationPicker — 位置选择器组件 (Phase LOC-3)
 * 
 * 对应 Telegram-iOS LocationPickerController
 * 
 * 功能:
 * - 打开时自动请求 GPS 权限 + 获取当前位置
 * - 显示加载状态 → 真实 GPS 坐标
 * - 发送当前位置（静态）
 * - 分享实时位置（15 分钟 / 1 小时 / 8 小时）
 * - 权限拒绝时显示引导提示
 */
@Component
public class LocationPicker {
    @State var currentLat: Float64 = 0.0
    @State var currentLong: Float64 = 0.0
    @State var locationName: String = ""
    @State var isLoadingLocation: Bool = true
    @State var hasPermission: Bool = true
    @State var errorMessage: String = ""
    @State var showDurationPicker: Bool = false
    @State var locationReady: Bool = false

    public var onSendLocation: (Float64, Float64, String) -> Unit = { _lat: Float64, _lng: Float64, _name: String => }
    public var onSendLiveLocation: (Float64, Float64, Int64) -> Unit = { _lat: Float64, _lng: Float64, _duration: Int64 => }
    public var onClose: () -> Unit = { => }

    protected func aboutToAppear() {
        this.requestGPSLocation()
    }

    private func requestGPSLocation(): Unit {
        this.isLoadingLocation = true
        this.errorMessage = ""
        ensureLocationPermission({ granted: Bool =>
            if (granted) {
                launch { this.hasPermission = true }
                spawn {
                    let result = getCurrentDeviceLocation()
                    if (result.success) {
                        let lat = result.latitude
                        let lng = result.longitude
                        let name = formatCoordinates(lat, lng)
                        launch {
                            this.currentLat = lat
                            this.currentLong = lng
                            this.locationName = name
                            this.locationReady = true
                            this.isLoadingLocation = false
                        }
                        Hilog.info(0, "CjTelegram", "[LocationPicker] GPS ready")
                    } else {
                        let errMsg = result.errorMessage
                        launch {
                            this.errorMessage = errMsg
                            this.isLoadingLocation = false
                        }
                        Hilog.info(0, "CjTelegram", "[LocationPicker] GPS failed")
                    }
                }
            } else {
                launch {
                    this.hasPermission = false
                    this.isLoadingLocation = false
                }
                Hilog.info(0, "CjTelegram", "[LocationPicker] Permission denied")
            }
        })
    }

    private func getMapAreaText(): String {
        if (this.isLoadingLocation) {
            return "正在获取位置..."
        }
        if (!this.hasPermission) {
            return "未授权位置权限"
        }
        if (this.errorMessage.size > 0) {
            return this.errorMessage
        }
        return this.locationName
    }

    private func getSubtitleText(): String {
        if (this.locationReady) {
            return this.locationName
        }
        return "等待 GPS 定位"
    }

    private func getLiveDurationText(seconds: Int64): String {
        if (seconds == 900) { return "15 分钟" }
        if (seconds == 3600) { return "1 小时" }
        if (seconds == 28800) { return "8 小时" }
        return "${seconds} 秒"
    }

    public func build() {
        Column {
            // 标题栏
            Row {
                Text("取消")
                    .fontSize(17)
                    .fontColor(0x0088CC)
                    .onClick({ evt =>
                        this.onClose()
                    })

                Blank()

                Text("位置")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)

                Blank()
                Row {}.width(50)
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .backgroundColor(0xFFFFFF)
            .alignItems(VerticalAlign.Center)

            // 地图占位 + GPS 状态
            Column {
                if (this.isLoadingLocation) {
                    LoadingProgress()
                        .width(48)
                        .height(48)
                        .color(0x0088CC)
                    Text("正在获取位置...")
                        .fontSize(14)
                        .fontColor(0x8E8E93)
                        .margin(top: 12)
                } else {
                    if (!this.hasPermission) {
                        Text("📍")
                            .fontSize(40)
                        Text("需要位置权限")
                            .fontSize(16)
                            .fontColor(0xFF3B30)
                            .margin(top: 8)
                        Text("请在系统设置中授权位置权限")
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                            .margin(top: 4)
                        Text("重新请求权限")
                            .fontSize(15)
                            .fontColor(0x0088CC)
                            .margin(top: 12)
                            .onClick({ evt =>
                                this.requestGPSLocation()
                            })
                    } else {
                        Text("📍")
                            .fontSize(48)
                        Text(this.getMapAreaText())
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .margin(top: 8)
                        if (this.locationReady) {
                            Text("Lat: " + this.currentLat.toString() + "  Lng: " + this.currentLong.toString())
                                .fontSize(12)
                                .fontColor(0xC7C7CC)
                                .margin(top: 4)
                        }
                    }
                }
            }
            .width(100.percent)
            .height(200)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .backgroundColor(0xE8E8E8)

            // 操作按钮列表
            Column {
                // 发送当前位置
                Row {
                    Text("📍")
                        .fontSize(20)
                        .margin(right: 12)
                    Column {
                        Text("发送当前位置")
                            .fontSize(17)
                            .fontColor(if (this.locationReady) { 0x000000 } else { 0xC7C7CC })
                        Text(this.getSubtitleText())
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                            .margin(top: 2)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                }
                .width(100.percent)
                .height(60)
                .padding(left: 16, right: 16)
                .alignItems(VerticalAlign.Center)
                .onClick({ evt =>
                    if (this.locationReady) {
                        this.onSendLocation(this.currentLat, this.currentLong, this.locationName)
                    }
                })

                Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)

                // 分享实时位置（展开/收起持续时间选项）
                Row {
                    Text("🔴")
                        .fontSize(20)
                        .margin(right: 12)
                    Column {
                        Text("分享实时位置")
                            .fontSize(17)
                            .fontColor(if (this.locationReady) { 0x000000 } else { 0xC7C7CC })
                        Text("对方可实时查看您的位置")
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                            .margin(top: 2)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                    Text(if (this.showDurationPicker) { "▲" } else { "▼" })
                        .fontSize(12)
                        .fontColor(0xC7C7CC)
                }
                .width(100.percent)
                .height(60)
                .padding(left: 16, right: 16)
                .alignItems(VerticalAlign.Center)
                .onClick({ evt =>
                    if (this.locationReady) {
                        this.showDurationPicker = !this.showDurationPicker
                    }
                })

                // 持续时间选项（展开时显示）
                if (this.showDurationPicker) {
                    Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)

                    // 15 分钟
                    Row {
                        Text("⏱")
                            .fontSize(16)
                            .margin(left: 8, right: 12)
                        Text("15 分钟")
                            .fontSize(16)
                            .fontColor(0x0088CC)
                    }
                    .width(100.percent)
                    .height(48)
                    .padding(left: 48, right: 16)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor(0xF8F8F8)
                    .onClick({ evt =>
                        this.onSendLiveLocation(this.currentLat, this.currentLong, 900)
                    })

                    Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)

                    // 1 小时
                    Row {
                        Text("⏱")
                            .fontSize(16)
                            .margin(left: 8, right: 12)
                        Text("1 小时")
                            .fontSize(16)
                            .fontColor(0x0088CC)
                    }
                    .width(100.percent)
                    .height(48)
                    .padding(left: 48, right: 16)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor(0xF8F8F8)
                    .onClick({ evt =>
                        this.onSendLiveLocation(this.currentLat, this.currentLong, 3600)
                    })

                    Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)

                    // 8 小时
                    Row {
                        Text("⏱")
                            .fontSize(16)
                            .margin(left: 8, right: 12)
                        Text("8 小时")
                            .fontSize(16)
                            .fontColor(0x0088CC)
                    }
                    .width(100.percent)
                    .height(48)
                    .padding(left: 48, right: 16)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor(0xF8F8F8)
                    .onClick({ evt =>
                        this.onSendLiveLocation(this.currentLat, this.currentLong, 28800)
                    })
                }
            }
            .backgroundColor(0xFFFFFF)
            .borderRadius(12)
            .margin(left: 16, right: 16, top: 16)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xF2F2F7)
    }
}
