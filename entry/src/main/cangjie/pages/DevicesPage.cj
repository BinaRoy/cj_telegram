package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import std.sync.*
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.core.mtproto.*

/**
 * DevicesPage — 设备管理页面（活跃会话） (Phase J2)
 * 
 * 对应 TelegramHarmony DevicesPage.ets
 * 
 * 功能:
 * - 显示当前账号所有活跃会话
 * - 支持终止其他设备的会话
 * - 使用 account.getAuthorizations 获取会话列表
 */
@Component
public class DevicesPage {
    @Consume var pageStack: NavPathStack
    @State var devices: ArrayList<DeviceSessionItem> = ArrayList<DeviceSessionItem>()
    @State var isLoading: Bool = true
    @State var showTerminateConfirm: Bool = false
    @State var terminateDeviceName: String = ""
    @State var terminateHash: Int64 = 0

    public func aboutToAppear(): Unit {
        this.loadDevices()
    }

    func loadDevices(): Unit {
        let _ = spawn {
            var parsedDevices: ArrayList<DeviceSessionItem> = ArrayList<DeviceSessionItem>()
            try {
                let client = getMTProtoClient()
                let req = AccountGetAuthorizations()
                let responseData = client.sendRequest(req.toBytes())
                if (responseData.size > 0) {
                    parsedDevices = parseAuthorizations(responseData)
                    Hilog.info(0, "CjTelegram", "Devices loaded")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "Devices load error")
            }
            let devs = parsedDevices
            launch {
                this.devices = devs
                this.isLoading = false
            }
        }
    }

    func terminateSession(hash: Int64): Unit {
        let _ = spawn {
            var newList: ArrayList<DeviceSessionItem> = ArrayList<DeviceSessionItem>()
            var success = false
            try {
                let client = getMTProtoClient()
                let req = AccountResetAuthorization()
                req.hash = hash
                let _ = client.sendRequest(req.toBytes())
                Hilog.info(0, "CjTelegram", "Session terminated")
                for (d in this.devices) {
                    if (d.hash != hash) {
                        newList.add(d)
                    }
                }
                success = true
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "Terminate session error")
            }
            let ok = success
            let devList = newList
            launch {
                if (ok) { this.devices = devList }
                this.showTerminateConfirm = false
            }
        }
    }

    func terminateAllOther(): Unit {
        let _ = spawn {
            var newList: ArrayList<DeviceSessionItem> = ArrayList<DeviceSessionItem>()
            try {
                let client = getMTProtoClient()
                for (d in this.devices) {
                    if (!d.isCurrent) {
                        let req = AccountResetAuthorization()
                        req.hash = d.hash
                        let _ = client.sendRequest(req.toBytes())
                    }
                }
                for (d in this.devices) {
                    if (d.isCurrent) {
                        newList.add(d)
                    }
                }
                Hilog.info(0, "CjTelegram", "All other sessions terminated")
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "Terminate all error")
            }
            let list = newList
            launch { this.devices = list }
        }
    }

    public func build() {
        NavDestination() {
            Stack {
                Column {
                    // 导航栏
                    Row {
                        Text("← Back")
                            .fontSize(17)
                            .fontColor(0x0088CC)
                            .onClick({ evt =>
                                this.pageStack.pop()
                            })

                        Blank()

                        Text("Devices")
                            .fontSize(17)
                            .fontWeight(FontWeight.Bold)

                        Blank()
                        Row {}.width(70)
                    }
                    .width(100.percent)
                    .height(56)
                    .padding(left: 8, right: 8)
                    .backgroundColor(0xFFFFFF)
                    .alignItems(VerticalAlign.Center)

                    // 内容
                    if (this.isLoading) {
                        Column {
                            LoadingProgress()
                                .width(40)
                                .height(40)
                            Text("Loading devices...")
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                                .margin(top: 12)
                        }
                        .width(100.percent)
                        .layoutWeight(1)
                        .justifyContent(FlexAlign.Center)
                        .alignItems(HorizontalAlign.Center)
                    } else {
                        Scroll {
                            Column {
                                // 当前设备标题
                                Text("THIS DEVICE")
                                    .fontSize(13)
                                    .fontColor(0x8E8E93)
                                    .margin(left: 16, top: 24, bottom: 8)
                                    .width(100.percent)

                                // 当前设备
                                Column {
                                    ForEach(this.devices.toArray(), { device: DeviceSessionItem, _idx: Int64 =>
                                        if (device.isCurrent) {
                                            Row {
                                                // 设备图标
                                                Column {
                                                    Text("📱")
                                                        .fontSize(20)
                                                }
                                                .width(48)
                                                .height(48)
                                                .justifyContent(FlexAlign.Center)
                                                .alignItems(HorizontalAlign.Center)
                                                .backgroundColor(0xFFE8F8ED)
                                                .borderRadius(24)
                                                .margin(right: 12)

                                                Column {
                                                    Text(device.deviceName + " (Current)")
                                                        .fontSize(17)
                                                        .fontColor(0x000000)

                                                    Text(device.platform)
                                                        .fontSize(13)
                                                        .fontColor(0x8E8E93)
                                                        .margin(top: 2)

                                                    Text(device.location + " • Online")
                                                        .fontSize(13)
                                                        .fontColor(0xFF34C759)
                                                        .margin(top: 2)
                                                }
                                                .alignItems(HorizontalAlign.Start)
                                                .layoutWeight(1)
                                            }
                                            .width(100.percent)
                                            .padding(left: 16, right: 16, top: 12, bottom: 12)
                                        }
                                    })
                                }
                                .backgroundColor(0xFFFFFF)
                                .borderRadius(12)
                                .margin(left: 16, right: 16)

                                Text("Official Telegram app for HarmonyOS")
                                    .fontSize(13)
                                    .fontColor(0x8E8E93)
                                    .margin(left: 16, right: 16, top: 8)

                                // 其他设备标题
                                Text("ACTIVE SESSIONS")
                                    .fontSize(13)
                                    .fontColor(0x8E8E93)
                                    .margin(left: 16, top: 24, bottom: 8)
                                    .width(100.percent)

                                // 其他设备列表
                                Column {
                                    ForEach(this.devices.toArray(), { device: DeviceSessionItem, _idx: Int64 =>
                                        if (!device.isCurrent) {
                                            Column {
                                                Row {
                                                    Column {
                                                        Text("💻")
                                                            .fontSize(20)
                                                    }
                                                    .width(48)
                                                    .height(48)
                                                    .justifyContent(FlexAlign.Center)
                                                    .alignItems(HorizontalAlign.Center)
                                                    .backgroundColor(0xF2F2F7)
                                                    .borderRadius(24)
                                                    .margin(right: 12)

                                                    Column {
                                                        Text(device.deviceName)
                                                            .fontSize(17)
                                                            .fontColor(0x000000)

                                                        Text(device.platform)
                                                            .fontSize(13)
                                                            .fontColor(0x8E8E93)
                                                            .margin(top: 2)

                                                        Text(device.location + " • " + device.lastActive)
                                                            .fontSize(13)
                                                            .fontColor(0x8E8E93)
                                                            .margin(top: 2)
                                                    }
                                                    .alignItems(HorizontalAlign.Start)
                                                    .layoutWeight(1)

                                                    Text("›")
                                                        .fontSize(20)
                                                        .fontColor(0xC7C7CC)
                                                }
                                                .width(100.percent)
                                                .padding(left: 16, right: 16, top: 12, bottom: 12)
                                                .onClick({ evt =>
                                                    this.terminateDeviceName = device.deviceName
                                                    this.terminateHash = device.hash
                                                    this.showTerminateConfirm = true
                                                })

                                                Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 76)
                                            }
                                        }
                                    })
                                }
                                .backgroundColor(0xFFFFFF)
                                .borderRadius(12)
                                .margin(left: 16, right: 16)

                                // 终止所有其他会话
                                Column {
                                    Row {
                                        Text("Terminate All Other Sessions")
                                            .fontSize(17)
                                            .fontColor(0xFF3B30)
                                    }
                                    .width(100.percent)
                                    .height(50)
                                    .justifyContent(FlexAlign.Center)
                                    .onClick({ evt =>
                                        this.terminateAllOther()
                                    })
                                }
                                .backgroundColor(0xFFFFFF)
                                .borderRadius(12)
                                .margin(left: 16, right: 16, top: 24)

                                Text("Logs out all devices except for this one.")
                                    .fontSize(13)
                                    .fontColor(0x8E8E93)
                                    .margin(left: 16, right: 16, top: 8, bottom: 40)
                            }
                        }
                        .layoutWeight(1)
                        .backgroundColor(0xF2F2F7)
                    }
                }
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0xF2F2F7)

                // 确认终止对话框
                if (this.showTerminateConfirm) {
                    Column {
                        Column {
                            Text("Terminate Session")
                                .fontSize(17)
                                .fontWeight(FontWeight.Bold)
                                .margin(bottom: 8)

                            Text("Are you sure you want to terminate the session on " + this.terminateDeviceName + "?")
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                                .textAlign(TextAlign.Center)
                                .margin(bottom: 20)

                            Row {
                                Text("Cancel")
                                    .fontSize(17)
                                    .fontColor(0x0088CC)
                                    .layoutWeight(1)
                                    .textAlign(TextAlign.Center)
                                    .onClick({ evt =>
                                        this.showTerminateConfirm = false
                                    })

                                Divider()
                                    .vertical(true)
                                    .height(44)
                                    .color(0xE5E5EA)
                                    .strokeWidth(1)

                                Text("Terminate")
                                    .fontSize(17)
                                    .fontColor(0xFF3B30)
                                    .layoutWeight(1)
                                    .textAlign(TextAlign.Center)
                                    .onClick({ evt =>
                                        this.terminateSession(this.terminateHash)
                                    })
                            }
                            .width(100.percent)
                            .height(44)
                        }
                        .width(80.percent)
                        .padding(20)
                        .backgroundColor(0xFFFFFF)
                        .borderRadius(14)
                    }
                    .width(100.percent)
                    .height(100.percent)
                    .backgroundColor(0x66000000)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    .onClick({ evt =>
                        this.showTerminateConfirm = false
                    })
                }
            }
        }
        .hideTitleBar(true)
    }
}

/**
 * 设备会话项数据
 */
public class DeviceSessionItem {
    public var hash: Int64 = 0
    public var deviceName: String = ""
    public var platform: String = ""
    public var appVersion: String = ""
    public var location: String = ""
    public var ip: String = ""
    public var lastActive: String = ""
    public var isCurrent: Bool = false

    public init(hash!: Int64 = 0, deviceName!: String = "", platform!: String = "",
                appVersion!: String = "", location!: String = "", ip!: String = "",
                lastActive!: String = "", isCurrent!: Bool = false) {
        this.hash = hash
        this.deviceName = deviceName
        this.platform = platform
        this.appVersion = appVersion
        this.location = location
        this.ip = ip
        this.lastActive = lastActive
        this.isCurrent = isCurrent
    }
}

/**
 * 解析 account.Authorizations 响应
 */
func parseAuthorizations(data: Array<Byte>): ArrayList<DeviceSessionItem> {
    let results = ArrayList<DeviceSessionItem>()
    try {
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()

        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            return results
        }

        // account.authorizations#4bff8ea0 authorization_ttl_days:int authorizations:Vector<Authorization>
        if (constructor == 0x4bff8ea0) {
            let _ = d.readInt32()  // authorization_ttl_days
            let vecCtor = d.readUInt32()
            if (vecCtor == 0x1cb5c415) {
                let count = d.readInt32()
                var i: Int32 = 0
                while (i < count && i < 20) {
                    let authCtor = d.readUInt32()
                    // authorization#ad01d61d
                    if (authCtor == 0xad01d61d) {
                        let flags = d.readInt32()
                        let isCurrent = (flags & 1) != 0
                        let hash = d.readInt64()
                        let _ = d.readString()  // device_model
                        let platform = d.readString()
                        let _ = d.readString()  // system_version
                        let _ = d.readInt32()    // api_id
                        let appName = d.readString()
                        let _ = d.readString()  // app_version
                        let _ = d.readInt32()    // date_created
                        let _ = d.readInt32()    // date_active
                        let ip = d.readString()
                        let country = d.readString()
                        let _ = d.readString()  // region

                        let item = DeviceSessionItem(
                            hash: hash,
                            deviceName: appName,
                            platform: platform,
                            location: country,
                            ip: ip,
                            lastActive: if (isCurrent) { "Online" } else { "..." },
                            isCurrent: isCurrent
                        )
                        results.add(item)
                    }
                    i += 1
                }
            }
        }
    } catch (_e: Exception) {
        Hilog.info(0, "CjTelegram", "Auth parse error")
    }
    return results
}
