package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.*
import ohos_app_cangjie_entry.services.*

/**
 * Phase P5-7: 创建频道页面（增强版）
 * 
 * 功能:
 * - 频道名称 + 描述表单
 * - 公开/私有切换
 * - 公开时输入用户名
 * - 调用 channels.createChannel API
 * - 公开频道: 额外调用 channels.updateUsername
 * - 错误处理: CHANNELS_TOO_MUCH, USERNAME_INVALID 等
 */
@Component
public class CreateChannelPage {
    @State var channelName: String = ""
    @State var channelDescription: String = ""
    @State var isPublic: Bool = false
    @State var channelUsername: String = ""
    @State var isCreating: Bool = false
    @State var resultText: String = ""
    @Consume var pageStack: NavPathStack
    
    private func createChannel(): Unit {
        if (this.channelName.isEmpty()) { return }
        this.isCreating = true
        this.resultText = ""
        let nameCopy = this.channelName
        let descCopy = this.channelDescription
        let isPublicCopy = this.isPublic
        let usernameCopy = this.channelUsername
        spawn {
            var result = ""
            try {
                let client = getMTProtoClient()
                let req = ChannelsCreateChannel()
                req.broadcast = true
                req.title = nameCopy
                req.about = descCopy
                
                Hilog.info(0, "CjTelegram", "[CreateChannel] Creating channel: ${nameCopy}")
                let responseData = client.sendRequest(req.toBytes())
                
                if (responseData.size < 4) {
                    result = "No response from server"
                } else {
                    let checkD = TLDeserializer(responseData)
                    let checkConstructor = checkD.readUInt32()
                    if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                        let errorCode = checkD.readInt32()
                        let errorMessage = checkD.readString()
                        result = this.formatError(errorMessage)
                        Hilog.info(0, "CjTelegram", "[CreateChannel] RPC error: ${errorCode} ${errorMessage}")
                    } else {
                        Hilog.info(0, "CjTelegram", "[CreateChannel] Channel created successfully!")
                        result = "Channel \"${nameCopy}\" created successfully!"
                        
                        var newChannelId: Int64 = 0
                        var newAccessHash: Int64 = 0
                        try {
                            newChannelId = this.extractChannelIdFromUpdates(responseData)
                            newAccessHash = this.extractAccessHashFromUpdates(responseData)
                        } catch (_: Exception) {
                            Hilog.info(0, "CjTelegram", "[CreateChannel] Could not extract channel ID from response")
                        }
                        
                        if (isPublicCopy && usernameCopy.size > 0 && newChannelId > 0) {
                            Hilog.info(0, "CjTelegram", "[CreateChannel] Setting username: @${usernameCopy}")
                            let usernameReq = ChannelsUpdateUsername()
                            let ch = InputPeerChannel()
                            ch.channelId = newChannelId
                            ch.accessHash = newAccessHash
                            usernameReq.channel = ch
                            usernameReq.username = usernameCopy
                            
                            let usernameResp = client.sendRequest(usernameReq.toBytes())
                            if (usernameResp.size >= 4) {
                                let ud = TLDeserializer(usernameResp)
                                let uCtor = ud.readUInt32()
                                if (uCtor == TLConstructors.RPC_ERROR || uCtor == 0x2144ca19) {
                                    let uErrCode = ud.readInt32()
                                    let uErrMsg = ud.readString()
                                    result = "Channel created, but username failed: ${this.formatError(uErrMsg)}"
                                    Hilog.info(0, "CjTelegram", "[CreateChannel] Username error: ${uErrCode} ${uErrMsg}")
                                } else {
                                    Hilog.info(0, "CjTelegram", "[CreateChannel] Username set: @${usernameCopy}")
                                }
                            }
                        }
                        
                        setChatListNeedsRefresh(true)
                    }
                }
            } catch (e: Exception) {
                result = "Error: ${e}"
                Hilog.info(0, "CjTelegram", "[CreateChannel] Exception: ${e}")
            }
            let finalResult = result
            launch {
                this.isCreating = false
                this.resultText = finalResult
            }
        }
    }
    
    private func formatError(msg: String): String {
        if (msg.contains("CHANNELS_TOO_MUCH")) {
            return "You have created too many channels"
        }
        if (msg.contains("USERNAME_INVALID")) {
            return "Invalid username format"
        }
        if (msg.contains("USERNAME_OCCUPIED")) {
            return "This username is already taken"
        }
        if (msg.contains("CHAT_TITLE_EMPTY")) {
            return "Channel name cannot be empty"
        }
        return "Error: ${msg}"
    }
    
    private func extractChannelIdFromUpdates(data: Array<Byte>): Int64 {
        // Scan for channel#83259464 or channel#8261ac61 constructor in raw bytes
        // channel constructor has id:long field after flags
        var pos: Int64 = 0
        while (pos + 8 <= data.size) {
            let b0 = UInt8(data[pos])
            let b1 = UInt8(data[pos + 1])
            let b2 = UInt8(data[pos + 2])
            let b3 = UInt8(data[pos + 3])
            // channel#83259464 → 64 94 25 83
            if (b0 == 0x64 && b1 == 0x94 && b2 == 0x25 && b3 == 0x83) {
                let rem = ByteUtils.slice(data, pos + 4, data.size)
                let d = TLDeserializer(rem)
                let _ = d.readInt32() // flags
                let channelId = d.readInt64()
                return channelId
            }
            // channel#8261ac61 (older)
            if (b0 == 0x61 && b1 == 0xAC && b2 == 0x61 && b3 == 0x82) {
                let rem = ByteUtils.slice(data, pos + 4, data.size)
                let d = TLDeserializer(rem)
                let _ = d.readInt32()
                let channelId = d.readInt64()
                return channelId
            }
            pos = pos + 1
        }
        return 0
    }
    
    private func extractAccessHashFromUpdates(data: Array<Byte>): Int64 {
        var pos: Int64 = 0
        while (pos + 16 <= data.size) {
            let b0 = UInt8(data[pos])
            let b1 = UInt8(data[pos + 1])
            let b2 = UInt8(data[pos + 2])
            let b3 = UInt8(data[pos + 3])
            if (b0 == 0x64 && b1 == 0x94 && b2 == 0x25 && b3 == 0x83) {
                let rem = ByteUtils.slice(data, pos + 4, data.size)
                let d = TLDeserializer(rem)
                let flags = d.readInt32()
                let _ = d.readInt64() // channel_id
                if ((flags & (1 << 13)) != 0) {
                    let accessHash = d.readInt64()
                    return accessHash
                }
            }
            pos = pos + 1
        }
        return 0
    }
    
    public func build() {
        NavDestination() {
            Column {
                // Channel Name
                Text("Channel Name")
                    .fontSize(13)
                    .fontColor(0x8E8E93)
                    .margin(top: 16, bottom: 4)
                    .alignSelf(ItemAlign.Start)
                
                TextInput(placeholder: "Enter channel name")
                    .width(100.percent)
                    .height(48)
                    .margin(bottom: 12)
                    .backgroundColor(0xF5F5F5)
                    .borderRadius(8)
                    .padding(left: 16, right: 16)
                    .onChange({ value: String => this.channelName = value })
                
                // Description
                Text("Description")
                    .fontSize(13)
                    .fontColor(0x8E8E93)
                    .margin(bottom: 4)
                    .alignSelf(ItemAlign.Start)
                
                TextInput(placeholder: "Describe your channel (optional)")
                    .width(100.percent)
                    .height(48)
                    .margin(bottom: 16)
                    .backgroundColor(0xF5F5F5)
                    .borderRadius(8)
                    .padding(left: 16, right: 16)
                    .onChange({ value: String => this.channelDescription = value })
                
                // Public/Private toggle
                Row {
                    Column {
                        Text("Public Channel")
                            .fontSize(16)
                            .fontColor(0x000000)
                        Text("Anyone can find and join your channel")
                            .fontSize(13)
                            .fontColor(0x8E8E93)
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                    
                    Toggle(ToggleType.Switch, isOn: this.isPublic)
                        .onChange({ isOn: Bool =>
                            this.isPublic = isOn
                        })
                }
                .width(100.percent)
                .padding(top: 12, bottom: 12)
                
                // Username field (visible only when public)
                if (this.isPublic) {
                    Text("Channel Link")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(top: 8, bottom: 4)
                        .alignSelf(ItemAlign.Start)
                    
                    Row {
                        Text("t.me/")
                            .fontSize(16)
                            .fontColor(0x8E8E93)
                            .margin(right: 4)
                        
                        TextInput(placeholder: "username")
                            .layoutWeight(1)
                            .height(44)
                            .backgroundColor(0xF5F5F5)
                            .borderRadius(8)
                            .padding(left: 12, right: 12)
                            .onChange({ value: String => this.channelUsername = value })
                    }
                    .width(100.percent)
                    .alignItems(VerticalAlign.Center)
                    .margin(bottom: 16)
                }
                
                // Info text
                Text("Channels are for broadcasting messages to an unlimited audience.")
                    .fontSize(13)
                    .fontColor(0x999999)
                    .margin(top: 8, bottom: 20)
                
                // Create button
                Button(if (this.isCreating) { "Creating..." } else { "Create Channel" })
                    .width(100.percent)
                    .height(48)
                    .fontSize(16)
                    .fontColor(0xFFFFFF)
                    .backgroundColor(if (this.channelName.isEmpty() || this.isCreating) { 0xCCCCCC } else { 0x317AFF })
                    .borderRadius(24)
                    .enabled(!this.channelName.isEmpty() && !this.isCreating)
                    .onClick({ evt => this.createChannel() })
                
                // Result text
                if (this.resultText.size > 0) {
                    Text(this.resultText)
                        .fontSize(14)
                        .fontColor(if (this.resultText.contains("Error") || this.resultText.contains("failed") || this.resultText.contains("too many") || this.resultText.contains("Invalid") || this.resultText.contains("taken")) { 0xFF3B30 } else { 0x34C759 })
                        .margin(top: 16)
                        .textAlign(TextAlign.Center)
                }
            }
            .width(100.percent)
            .height(100.percent)
            .padding(left: 16, right: 16)
            .backgroundColor(0xFFFFFF)
        }
        .title("New Channel")
    }
}
