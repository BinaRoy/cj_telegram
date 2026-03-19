package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.{getMTProtoClient, AccountGetPrivacy, AccountSetPrivacy, ContactsGetBlocked, TLDeserializer}
import ohos_app_cangjie_entry.components.AppLockComponent
import std.sync.*

/**
 * Privacy and Security Settings (Phase T4.2 — Real API)
 * 
 * Uses account.getPrivacy / account.setPrivacy for each privacy key.
 * Uses contacts.getBlocked for blocked users count.
 */
@Component
public class PrivacySettingsPage {
    @Consume var pageStack: NavPathStack
    
    // Privacy values: "everybody", "contacts", "nobody"
    @State var phoneNumberPrivacy: String = "contacts"
    @State var lastSeenPrivacy: String = "everybody"
    @State var profilePhotoPrivacy: String = "everybody"
    @State var forwardsPrivacy: String = "everybody"
    @State var groupsPrivacy: String = "everybody"
    @State var callsPrivacy: String = "everybody"
    @State var voiceMessagesPrivacy: String = "everybody"
    
    @State var blockedCount: Int32 = 0
    @State var isLoading: Bool = true
    
    public func aboutToAppear(): Unit {
        this.loadPrivacySettings()
    }
    
    private func loadPrivacySettings(): Unit {
        let _ = spawn {
            var phone = "contacts"
            var lastSeen = "everybody"
            var photo = "everybody"
            var fwd = "everybody"
            var groups = "everybody"
            var calls = "everybody"
            var voice = "everybody"
            var blocked: Int32 = 0
            try {
                let client = getMTProtoClient()
                phone = this.fetchPrivacy(0x0352dafa)
                lastSeen = this.fetchPrivacy(0x4f96cb18)
                photo = this.fetchPrivacy(0x5719bacc)
                fwd = this.fetchPrivacy(0xa4dd4c08)
                groups = this.fetchPrivacy(0xbdfb0426)
                calls = this.fetchPrivacy(0xfabadc5f)
                voice = this.fetchPrivacy(0xaee69d68)
                let blockedReq = ContactsGetBlocked()
                blockedReq.limit = 1
                let blockedData = client.sendRequest(blockedReq.toBytes())
                blocked = this.parseBlockedCount(blockedData)
                Hilog.info(0, "CjTelegram", "[PrivacySettings] Loaded all privacy settings, blocked=${blocked}")
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[PrivacySettings] Error: ${e}")
            }
            let p = phone
            let l = lastSeen
            let ph = photo
            let f = fwd
            let gr = groups
            let cl = calls
            let v = voice
            let bl = blocked
            launch {
                this.phoneNumberPrivacy = p
                this.lastSeenPrivacy = l
                this.profilePhotoPrivacy = ph
                this.forwardsPrivacy = f
                this.groupsPrivacy = gr
                this.callsPrivacy = cl
                this.voiceMessagesPrivacy = v
                this.blockedCount = bl
                this.isLoading = false
            }
        }
    }
    
    private func fetchPrivacy(keyConstructor: UInt32): String {
        try {
            let client = getMTProtoClient()
            let req = AccountGetPrivacy()
            req.keyConstructor = keyConstructor
            let data = client.sendRequest(req.toBytes())
            return this.parsePrivacyRules(data)
        } catch (e: Exception) {
            return "everybody"
        }
    }
    
    /**
     * Parse account.privacyRules#50a04e45 rules:Vector<PrivacyRule> ...
     * PrivacyRule constructors:
     *   privacyValueAllowAll#65427b82
     *   privacyValueAllowContacts#fffe1bac
     *   privacyValueDisallowAll#8b73e763
     */
    private func parsePrivacyRules(data: Array<Byte>): String {
        if (data.size < 8) { return "everybody" }
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor == 0x50a04e45) {
            // Vector<PrivacyRule>
            let vecConst = d.readUInt32()
            let count = d.readInt32()
            if (count > 0) {
                let ruleConstructor = d.readUInt32()
                if (ruleConstructor == 0x65427b82) { return "everybody" }
                if (ruleConstructor == 0xfffe1bac) { return "contacts" }
                if (ruleConstructor == 0x8b73e763) { return "nobody" }
            }
        }
        return "everybody"
    }
    
    private func parseBlockedCount(data: Array<Byte>): Int32 {
        if (data.size < 8) { return 0 }
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        // contacts.blocked#0ade1591 blocked:Vector<PeerBlocked> chats:Vector<Chat> users:Vector<User>
        // contacts.blockedSlice#e1664194 count:int ...
        if (constructor == 0xe1664194) {
            return d.readInt32()
        }
        if (constructor == 0x0ade1591) {
            // Full list — count is vector size
            let vecConst = d.readUInt32()
            return d.readInt32()
        }
        return 0
    }
    
    private func getPrivacyDisplayText(value: String): String {
        if (value == "everybody") { return "Everybody" }
        if (value == "contacts") { return "My Contacts" }
        if (value == "nobody") { return "Nobody" }
        return value
    }
    
    private func cyclePrivacy(current: String): String {
        if (current == "everybody") { return "contacts" }
        if (current == "contacts") { return "nobody" }
        return "everybody"
    }
    
    private func privacyToRule(value: String): UInt32 {
        if (value == "everybody") { return 0x184b35ce }   // inputPrivacyValueAllowAll
        if (value == "contacts") { return 0x0d09e07b }     // inputPrivacyValueAllowContacts
        return 0xd66b66c9                                   // inputPrivacyValueDisallowAll
    }
    
    private func updatePrivacy(keyConstructor: UInt32, value: String): Unit {
        let _ = spawn {
            var confirmedValue: String = value
            var success = false
            try {
                let client = getMTProtoClient()
                let req = AccountSetPrivacy()
                req.keyConstructor = keyConstructor
                req.ruleConstructor = this.privacyToRule(value)
                let responseData = client.sendRequest(req.toBytes())
                if (responseData.size >= 4) {
                    let checkD = TLDeserializer(responseData)
                    let checkCtor = checkD.readUInt32()
                    if (checkCtor == 0x2144ca19) {
                        let errorCode = checkD.readInt32()
                        let errorMsg = checkD.readString()
                        Hilog.info(0, "CjTelegram", "[PrivacySettings] RPC Error: ${errorCode} ${errorMsg}")
                        confirmedValue = this.fetchPrivacy(keyConstructor)
                    } else {
                        confirmedValue = this.fetchPrivacy(keyConstructor)
                        success = true
                        Hilog.info(0, "CjTelegram", "[PrivacySettings] Updated key 0x${keyConstructor} confirmed: ${confirmedValue}")
                    }
                } else {
                    confirmedValue = this.fetchPrivacy(keyConstructor)
                    success = true
                    Hilog.info(0, "CjTelegram", "[PrivacySettings] Updated key 0x${keyConstructor} confirmed: ${confirmedValue}")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[PrivacySettings] Error updating: ${e}")
            }
            let valToApply = confirmedValue
            let kc = keyConstructor
            launch { this.applyPrivacyValue(kc, valToApply) }
        }
    }

    private func applyPrivacyValue(keyConstructor: UInt32, value: String) {
        if (keyConstructor == 0x0352dafa) { this.phoneNumberPrivacy = value }
        else if (keyConstructor == 0x4f96cb18) { this.lastSeenPrivacy = value }
        else if (keyConstructor == 0x5719bacc) { this.profilePhotoPrivacy = value }
        else if (keyConstructor == 0xa4dd4c08) { this.forwardsPrivacy = value }
        else if (keyConstructor == 0xbdfb0426) { this.groupsPrivacy = value }
        else if (keyConstructor == 0xfabadc5f) { this.callsPrivacy = value }
        else if (keyConstructor == 0xaee69d68) { this.voiceMessagesPrivacy = value }
    }
    
    public func build() {
        NavDestination() {
        Column {
            // Navigation bar
            Row {
                Text("← Back")
                    .fontSize(16)
                    .fontColor(0x317AFF)
                    .onClick({ evt => this.pageStack.pop() })
                Blank().layoutWeight(1)
                Text("Privacy and Security")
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
                    Text("Loading privacy settings...")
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
                    // PRIVACY section
                    Text("PRIVACY")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 16, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        // Phone Number
                        Row {
                            Text("Phone Number")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text(this.getPrivacyDisplayText(this.phoneNumberPrivacy))
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                            Text("›").fontSize(20).fontColor(0xC7C7CC).margin(left: 8)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.phoneNumberPrivacy = this.cyclePrivacy(this.phoneNumberPrivacy)
                            this.updatePrivacy(0x0352dafa, this.phoneNumberPrivacy)
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        // Last Seen & Online
                        Row {
                            Text("Last Seen & Online")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text(this.getPrivacyDisplayText(this.lastSeenPrivacy))
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                            Text("›").fontSize(20).fontColor(0xC7C7CC).margin(left: 8)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.lastSeenPrivacy = this.cyclePrivacy(this.lastSeenPrivacy)
                            this.updatePrivacy(0x4f96cb18, this.lastSeenPrivacy)
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        // Profile Photo
                        Row {
                            Text("Profile Photo")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text(this.getPrivacyDisplayText(this.profilePhotoPrivacy))
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                            Text("›").fontSize(20).fontColor(0xC7C7CC).margin(left: 8)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.profilePhotoPrivacy = this.cyclePrivacy(this.profilePhotoPrivacy)
                            this.updatePrivacy(0x5719bacc, this.profilePhotoPrivacy)
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        // Forwarded Messages
                        Row {
                            Text("Forwarded Messages")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text(this.getPrivacyDisplayText(this.forwardsPrivacy))
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                            Text("›").fontSize(20).fontColor(0xC7C7CC).margin(left: 8)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.forwardsPrivacy = this.cyclePrivacy(this.forwardsPrivacy)
                            this.updatePrivacy(0xa4dd4c08, this.forwardsPrivacy)
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        // Calls
                        Row {
                            Text("Calls")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text(this.getPrivacyDisplayText(this.callsPrivacy))
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                            Text("›").fontSize(20).fontColor(0xC7C7CC).margin(left: 8)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.callsPrivacy = this.cyclePrivacy(this.callsPrivacy)
                            this.updatePrivacy(0xfabadc5f, this.callsPrivacy)
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        // Groups
                        Row {
                            Text("Groups")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text(this.getPrivacyDisplayText(this.groupsPrivacy))
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                            Text("›").fontSize(20).fontColor(0xC7C7CC).margin(left: 8)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.groupsPrivacy = this.cyclePrivacy(this.groupsPrivacy)
                            this.updatePrivacy(0xbdfb0426, this.groupsPrivacy)
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        // Voice Messages
                        Row {
                            Text("Voice Messages")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text(this.getPrivacyDisplayText(this.voiceMessagesPrivacy))
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                            Text("›").fontSize(20).fontColor(0xC7C7CC).margin(left: 8)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.voiceMessagesPrivacy = this.cyclePrivacy(this.voiceMessagesPrivacy)
                            this.updatePrivacy(0xaee69d68, this.voiceMessagesPrivacy)
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16)
                    
                    // SECURITY section
                    Text("SECURITY")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        // Two-Step Verification
                        Row {
                            Text("🔐")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("Two-Step Verification")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text("›").fontSize(20).fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("TwoFactorAuthPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)
                        
                        // Passcode Lock (AppLockComponent - uses AppLockService)
                        Row {
                            AppLockComponent(onNavigateToFullPage: { =>
                                this.pageStack.pushPathByName("AppLockPage", "")
                            })
                        }
                        .width(100.percent)
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)
                        
                        // Blocked Users
                        Row {
                            Text("🚫")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("Blocked Users")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text("${this.blockedCount}")
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                            Text("›").fontSize(20).fontColor(0xC7C7CC).margin(left: 8)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("BlacklistPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)
                        
                        // Devices
                        Row {
                            Text("📱")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("Devices")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text("›").fontSize(20).fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("DevicesPage", "")
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16)
                    
                    // AUTO-DELETE section
                    Text("AUTO-DELETE MESSAGES")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Row {
                            Text("⏱")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("Auto-Delete Timer")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text("Off")
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                            Text("›").fontSize(20).fontColor(0xC7C7CC).margin(left: 8)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16)
                    
                    Text("If enabled, all new chats will have messages auto-deleted after the selected time period.")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, right: 16, top: 8, bottom: 32)
                        .width(100.percent)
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
