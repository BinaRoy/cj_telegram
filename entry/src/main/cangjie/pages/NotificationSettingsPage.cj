package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.{getMTProtoClient, AccountGetNotifySettings, AccountUpdateNotifySettings, TLDeserializer}
import std.sync.*

/**
 * 通知设置页面（Phase T4.1 — 真实 API 集成）
 * 
 * 使用 account.getNotifySettings / account.updateNotifySettings 与服务器同步
 * 
 * InputNotifyPeer types:
 *   - inputNotifyUsers#193b4417 (私聊)
 *   - inputNotifyChats#4a95e84e (群组)
 *   - inputNotifyBroadcasts#b1db7c7e (频道)
 */
@Component
public class NotificationSettingsPage {
    @Consume var pageStack: NavPathStack
    
    @State var messageNotifications: Bool = true
    @State var groupNotifications: Bool = true
    @State var channelNotifications: Bool = true
    @State var inAppSounds: Bool = true
    @State var inAppVibrate: Bool = true
    @State var inAppPreview: Bool = true
    @State var badgeCounter: Bool = true
    @State var isLoading: Bool = true
    
    public func aboutToAppear(): Unit {
        this.loadNotifySettings()
    }
    
    private func loadNotifySettings(): Unit {
        let _ = spawn {
            var msgNotif = true
            var groupNotif = true
            var channelNotif = true
            try {
                let client = getMTProtoClient()
                let reqUsers = AccountGetNotifySettings()
                reqUsers.peerType = "users"
                let usersData = client.sendRequest(reqUsers.toBytes())
                msgNotif = this.parseMuteState(usersData)
                let reqChats = AccountGetNotifySettings()
                reqChats.peerType = "chats"
                let chatsData = client.sendRequest(reqChats.toBytes())
                groupNotif = this.parseMuteState(chatsData)
                let reqBroadcasts = AccountGetNotifySettings()
                reqBroadcasts.peerType = "broadcasts"
                let broadcastsData = client.sendRequest(reqBroadcasts.toBytes())
                channelNotif = this.parseMuteState(broadcastsData)
                Hilog.info(0, "CjTelegram", "[NotificationSettings] Loaded: users=${msgNotif}, chats=${groupNotif}, broadcasts=${channelNotif}")
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[NotificationSettings] Error loading: ${e}")
            }
            let m = msgNotif
            let g = groupNotif
            let c = channelNotif
            launch {
                this.messageNotifications = m
                this.groupNotifications = g
                this.channelNotifications = c
                this.isLoading = false
            }
        }
    }
    
    /**
     * Parse PeerNotifySettings response to determine if notifications are enabled
     * PeerNotifySettings#99622c0c flags:# show_previews:flags.0?Bool silent:flags.1?Bool mute_until:flags.2?int ...
     */
    private func parseMuteState(data: Array<Byte>): Bool {
        if (data.size < 8) { return true }
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor == 0x99622c0c) {
            let flags = d.readInt32()
            // Check show_previews (bit 0)
            if ((flags & 1) != 0) {
                let _ = d.readUInt32()  // boolTrue/boolFalse
            }
            // Check silent (bit 1)
            if ((flags & 2) != 0) {
                let _ = d.readUInt32()
            }
            // Check mute_until (bit 2) — 0 means unmuted, 2147483647 means muted forever
            if ((flags & 4) != 0) {
                let muteUntil = d.readInt32()
                return muteUntil == 0
            }
            return true
        }
        return true
    }
    
    private func updateNotifySettings(peerType: String, enabled: Bool): Unit {
        let _ = spawn {
            var needRevert = false
            try {
                let client = getMTProtoClient()
                let req = AccountUpdateNotifySettings()
                req.peerType = peerType
                req.muteUntil = if (enabled) { 0 } else { 2147483647 }
                req.showPreviews = if (enabled) { this.inAppPreview } else { false }
                req.silent = if (enabled) { !this.inAppSounds } else { true }
                let responseData = client.sendRequest(req.toBytes())
                if (responseData.size >= 4) {
                    let checkD = TLDeserializer(responseData)
                    let checkCtor = checkD.readUInt32()
                    if (checkCtor == 0x2144ca19) {
                        let errorCode = checkD.readInt32()
                        let errorMsg = checkD.readString()
                        Hilog.info(0, "CjTelegram", "[NotificationSettings] RPC Error: ${errorCode} ${errorMsg}")
                        needRevert = true
                    }
                } else {
                    Hilog.info(0, "CjTelegram", "[NotificationSettings] Updated ${peerType}: enabled=${enabled}")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[NotificationSettings] Error updating ${peerType}: ${e}")
                needRevert = true
            }
            if (needRevert) {
                launch { this.revertToggle(peerType, !enabled) }
            }
        }
    }

    private func revertToggle(peerType: String, revertTo: Bool) {
        if (peerType == "users") { this.messageNotifications = revertTo }
        else if (peerType == "chats") { this.groupNotifications = revertTo }
        else if (peerType == "broadcasts") { this.channelNotifications = revertTo }
    }

    /**
     * 更新所有三种 peer 类型的预览/声音/静音设置
     */
    private func updateAllInAppSettings(): Unit {
        let peerTypes = ["users", "chats", "broadcasts"]
        let preview = this.inAppPreview
        let sounds = this.inAppSounds
        let msgNotif = this.messageNotifications
        let groupNotif = this.groupNotifications
        let channelNotif = this.channelNotifications
        let _ = spawn {
            try {
                let client = getMTProtoClient()
                for (peerType in peerTypes) {
                    let req = AccountUpdateNotifySettings()
                    req.peerType = peerType
                    let isMuted = if (peerType == "users") { !msgNotif }
                        else if (peerType == "chats") { !groupNotif }
                        else { !channelNotif }
                    req.muteUntil = if (isMuted) { 2147483647 } else { 0 }
                    req.showPreviews = preview
                    req.silent = !sounds
                    let _ = client.sendRequest(req.toBytes())
                }
                Hilog.info(0, "CjTelegram", "[NotificationSettings] Updated in-app settings: preview=${preview}, sounds=${sounds}")
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[NotificationSettings] Error updating in-app: ${e}")
            }
        }
    }
    
    public func build() {
        NavDestination() {
        Column {
            // 导航栏
            Row {
                Text("← Back")
                    .fontSize(16)
                    .fontColor(0x317AFF)
                    .onClick({ evt => this.pageStack.pop() })
                Blank().layoutWeight(1)
                Text("Notifications")
                    .fontSize(18)
                    .fontWeight(FontWeight.Bold)
                Blank().layoutWeight(1)
                Row { }.width(60)
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .backgroundColor(0xFFFFFF)
            .alignItems(VerticalAlign.Center)
            
            if (this.isLoading) {
                Column {
                    LoadingProgress().width(32).height(32)
                    Text("Loading settings...")
                        .fontSize(14)
                        .fontColor(0x8E8E93)
                        .margin(top: 8)
                }
                .width(100.percent)
                .layoutWeight(1)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
            } else {
            Scroll {
                Column {
                    // Message Notifications
                    Text("MESSAGE NOTIFICATIONS")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 16, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Row {
                            Text("Private Chats")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.messageNotifications)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.messageNotifications = isOn
                                    this.updateNotifySettings("users", isOn)
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        Row {
                            Text("Group Chats")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.groupNotifications)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.groupNotifications = isOn
                                    this.updateNotifySettings("chats", isOn)
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        Row {
                            Text("Channels")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.channelNotifications)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.channelNotifications = isOn
                                    this.updateNotifySettings("broadcasts", isOn)
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16)
                    
                    // In-App Notifications
                    Text("IN-APP NOTIFICATIONS")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Row {
                            Text("Sounds")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.inAppSounds)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.inAppSounds = isOn
                                    this.updateAllInAppSettings()
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        Row {
                            Text("Text Tone")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text(">")
                                .fontSize(16)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ _ => this.pageStack.pushPathByName("NotificationSoundSelectionPage", "") })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        Row {
                            Text("Vibrate")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.inAppVibrate)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.inAppVibrate = isOn
                                    this.updateAllInAppSettings()
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        Row {
                            Text("Message Preview")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.inAppPreview)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.inAppPreview = isOn
                                    this.updateAllInAppSettings()
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16)
                    
                    // Badge Counter
                    Text("BADGE COUNTER")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Row {
                            Text("Include Muted Chats")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.badgeCounter)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.badgeCounter = isOn
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16, bottom: 32)
                    
                    // Reset section
                    Column {
                        Row {
                            Text("Reset All Notifications")
                                .fontSize(17)
                                .fontColor(0xFF3B30)
                                .layoutWeight(1)
                                .textAlign(TextAlign.Center)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.messageNotifications = true
                            this.groupNotifications = true
                            this.channelNotifications = true
                            this.updateNotifySettings("users", true)
                            this.updateNotifySettings("chats", true)
                            this.updateNotifySettings("broadcasts", true)
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16, bottom: 32)
                }
            }
            .layoutWeight(1)
            .backgroundColor(0xF2F2F7)
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xF2F2F7)
        }
        .hideTitleBar(true)
    }
}
