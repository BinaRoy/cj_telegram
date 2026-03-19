package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.services.setPendingLanguagePreviewIdentifier
import ohos_app_cangjie_entry.core.storage.getAuthStorage
import kit.AbilityKit.Want
import kit.AbilityKit.Flags

/**
 * Settings Page — Telegram iOS Style
 * 
 * Exact replica of Telegram-iOS Settings interface:
 * - Centered profile header (avatar, name, phone)
 * - Set Profile Photo / Set Username CTAs
 * - My Profile section
 * - Saved Messages / Recent Calls / Devices / Chat Folders
 * - Notifications / Privacy / Data / Appearance / Power Saving / Language
 * - Telegram Premium / My Stars / Telegram Business / Send a Gift
 * - Ask a Question / Telegram FAQ / Telegram Features
 * 
 * iOS 文件参考:
 * - submodules/TelegramUI/Sources/Settings/SettingsController.swift
 * - submodules/TelegramUI/Sources/PeerInfo/PeerInfoScreen.swift
 */
@Component
public class SettingsPage {
    @Consume var pageStack: NavPathStack
    @Consume var isLoggedIn: Bool
    
    @State var userName: String = "User"
    @State var userPhone: String = ""
    @State var username: String = ""
    @State var avatarText: String = "U"
    @State var showLogoutDialog: Bool = false
    @State var toastMessage: String = ""
    @State var showToast: Bool = false
    @State var searchQuery: String = ""
    @State var currentLangName: String = "English"
    @State var powerSavingOn: Bool = false
    
    protected override func aboutToAppear(): Unit {
        loadUserInfo()
        let storage = getAuthStorage()
        this.currentLangName = getLangDisplayName(storage.getLangCode())
        this.powerSavingOn = storage.getPowerSaving()
    }
    
    func loadUserInfo(): Unit {
        let authService = getRealAuthService()
        match (authService.getCurrentUser()) {
            case Some(user) =>
                let firstName = user.firstName
                let lastName = user.lastName
                this.userName = firstName
                if (lastName.size > 0) {
                    this.userName = "${firstName} ${lastName}"
                }
                this.username = user.username
                this.userPhone = user.phone
                // Build avatar initials (first letter of first + last name)
                if (firstName.size > 0) {
                    let firstRunes = firstName.toRuneArray()
                    if (lastName.size > 0) {
                        let lastRunes = lastName.toRuneArray()
                        this.avatarText = "${firstRunes[0].toString()}${lastRunes[0].toString()}"
                    } else {
                        this.avatarText = firstRunes[0].toString()
                    }
                } else {
                    this.avatarText = "U"
                }
                Hilog.info(0, "CjTelegram", "[SettingsPage] Loaded user: ${this.userName}")
            case None =>
                Hilog.info(0, "CjTelegram", "[SettingsPage] No current user")
        }
    }
    
    private func showToastMsg(msg: String): Unit {
        this.toastMessage = msg
        this.showToast = true
        let _ = spawn {
            sleep(Duration.second * 2)
            launch { this.showToast = false }
        }
    }

    private func matchesSearch(label: String): Bool {
        if (this.searchQuery.size == 0) { return true }
        return label.toAsciiLower().contains(this.searchQuery.toAsciiLower())
    }

    private func showSavedSection(): Bool {
        return this.matchesSearch("Saved Messages") || this.matchesSearch("Recent Calls") || this.matchesSearch("Devices") || this.matchesSearch("Chat Folders") || this.matchesSearch("Archive")
    }

    private func showSettingsSection(): Bool {
        return this.matchesSearch("Notifications") || this.matchesSearch("Privacy") || this.matchesSearch("Passport") || this.matchesSearch("Change Phone") || this.matchesSearch("Data") || this.matchesSearch("Address") || this.matchesSearch("Telegram VoIP") || this.matchesSearch("VoIP") || this.matchesSearch("Appearance") || this.matchesSearch("Power Saving") || this.matchesSearch("Language") || this.matchesSearch("Stickers") || this.matchesSearch("Sync") || this.matchesSearch("Backend") || this.matchesSearch("Log Out") || this.matchesSearch("Update") || this.matchesSearch("Permissions")
    }

    private func showPremiumSection(): Bool {
        return this.matchesSearch("Premium") || this.matchesSearch("Stars") || this.matchesSearch("Business") || this.matchesSearch("Gift")
    }

    private func showHelpSection(): Bool {
        return this.matchesSearch("Question") || this.matchesSearch("FAQ") || this.matchesSearch("Features")
    }

    private func getLangDisplayName(code: String): String {
        if (code == "en") { return "English" }
        if (code == "zh-hans-raw") { return "简体中文" }
        if (code == "ja-raw") { return "日本語" }
        if (code == "ko") { return "한국어" }
        if (code == "de") { return "Deutsch" }
        if (code == "ru") { return "Русский" }
        if (code == "es") { return "Español" }
        if (code == "fr") { return "Français" }
        return "English"
    }

    private func openUrl(url: String): Unit {
        match (getGlobalAbilityContext()) {
            case Some(ctx) =>
                let want = Want(
                    action: "ohos.want.action.viewData",
                    uri: url
                )
                try {
                    ctx.startAbility(want)
                    Hilog.info(0, "CjTelegram", "[SettingsPage] Opening URL: ${url}")
                } catch (e: Exception) {
                    this.showToastMsg("Cannot open URL")
                    Hilog.info(0, "CjTelegram", "[SettingsPage] openUrl failed: ${e}")
                }
            case None =>
                this.showToastMsg("Cannot open URL")
        }
    }

    public func build() {
        Column {
            // Main scrollable content
            Scroll {
                Column {
                    // ====================================================================
                    // SEARCH BAR
                    // ====================================================================
                    Row {
                        Text("🔍")
                            .fontSize(16)
                            .margin(right: 8)
                        TextInput(placeholder: "Search Settings", text: this.searchQuery)
                            .layoutWeight(1)
                            .height(36)
                            .fontSize(16)
                            .backgroundColor(0xE5E5EA)
                            .borderRadius(8)
                            .onChange({ value: String =>
                                this.searchQuery = value
                            })
                    }
                    .width(100.percent)
                    .padding(left: 16, right: 16, top: 12, bottom: 8)
                    .backgroundColor(0xF2F2F7)
                    
                    // ====================================================================
                    // PROFILE HEADER — avatar, name, phone (centered, iOS style)
                    // ====================================================================
                    Column {
                        // Top action row: QR code (left) ... Edit (right)
                        Row {
                            Text("⊞")
                                .fontSize(24)
                                .fontColor(0x007AFF)
                                .onClick({ evt =>
                                    this.showToastMsg("QR code feature coming soon")
                                })
                            
                            Blank().layoutWeight(1)
                            
                            Text("Edit")
                                .fontSize(17)
                                .fontColor(0x007AFF)
                                .onClick({ evt =>
                                    this.pageStack.pushPathByName("EditProfilePage", "")
                                })
                        }
                        .width(100.percent)
                        .padding(left: 16, right: 16, top: 10)
                        
                        // Large avatar circle
                        Text(this.avatarText)
                            .fontSize(36)
                            .fontColor(0xFFFFFF)
                            .width(90)
                            .height(90)
                            .borderRadius(45)
                            .backgroundColor(0xFA790F)
                            .textAlign(TextAlign.Center)
                            .margin(top: 12)
                        
                        // Display name
                        Text(this.userName)
                            .fontSize(25)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0x000000)
                            .margin(top: 10)
                        
                        // Phone number
                        if (this.userPhone.size > 0) {
                            Text("+${this.userPhone}")
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                                .margin(top: 3)
                        }
                    }
                    .width(100.percent)
                    .alignItems(HorizontalAlign.Center)
                    .padding(bottom: 20)
                    
                    // ====================================================================
                    // SET PROFILE PHOTO / SET USERNAME — Blue CTA section
                    // ====================================================================
                    Column {
                        // Set Profile Photo
                        Row {
                            Column {
                                Text("📷")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x007AFF)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Set Profile Photo")
                                .fontSize(17)
                                .fontColor(0x007AFF)
                                .layoutWeight(1)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("EditProfilePage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Set Username
                        Row {
                            Column {
                                Text("@")
                                    .fontSize(16)
                                    .fontColor(0xFFFFFF)
                                    .fontWeight(FontWeight.Bold)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x007AFF)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Set Username")
                                .fontSize(17)
                                .fontColor(0x007AFF)
                                .layoutWeight(1)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            Hilog.info(0, "CjTelegram", "[SettingsPage] Set username tapped")
                            this.pageStack.pushPathByName("UsernameSettingsPage", "")
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16)
                    
                    // ====================================================================
                    // MY PROFILE — Single item section
                    // ====================================================================
                    Column {
                        Row {
                            Column {
                                Text("👤")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0xFF3B30)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("My Profile")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("EditProfilePage", "")
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16, top: 20)
                    
                    // ====================================================================
                    // SAVED / CALLS / DEVICES / FOLDERS / ARCHIVE — Navigation section
                    // ====================================================================
                    if (this.showSavedSection()) {
                    Column {
                        // Saved Messages
                        Row {
                            Column {
                                Text("🔖")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x007AFF)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Saved Messages")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            Hilog.info(0, "CjTelegram", "[SettingsPage] Saved messages tapped")
                            this.pageStack.pushPathByName("SavedMessagesPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Recent Calls
                        Row {
                            Column {
                                Text("📞")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x34C759)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Recent Calls")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("CallHistoryPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Devices
                        Row {
                            Column {
                                Text("💻")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0xFF9500)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Devices")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("DevicesPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Chat Folders
                        Row {
                            Column {
                                Text("📁")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x007AFF)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Chat Folders")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("ChatFoldersPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Archive
                        Row {
                            Column {
                                Text("📦")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x8E8E93)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Archive")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("ArchiveSettingsPage", "")
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16, top: 20)
                    }
                    
                    // ====================================================================
                    // NOTIFICATIONS / PRIVACY / DATA / APPEARANCE / POWER / LANGUAGE / STICKERS
                    // ====================================================================
                    if (this.showSettingsSection()) {
                    Column {
                        // Notifications and Sounds
                        Row {
                            Column {
                                Text("🔔")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0xFF3B30)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Notifications and Sounds")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("NotificationSettingsPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Privacy and Security
                        Row {
                            Column {
                                Text("🔒")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x8E8E93)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Privacy and Security")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("PrivacySettingsPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Telegram Passport
                        Row {
                            Column {
                                Text("🛂")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x34C759)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Telegram Passport")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("PassportPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Address (ItemListAddressItem — ILAI-INT-1, ItemListAddressService used in PassportPage)
                        Row {
                            Column {
                                Text("📍")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x34C759)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Address")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("PassportPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Change Phone Number (P6-10)
                        Row {
                            Column {
                                Text("📱")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x5856D6)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Change Phone Number")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("ChangePhonePage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Data and Storage
                        Row {
                            Column {
                                Text("💾")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x34C759)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Data and Storage")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("DataStorageSettingsPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Telegram VoIP
                        Row {
                            Column {
                                Text("📞")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x34C759)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Telegram VoIP")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("TelegramVoipPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Appearance
                        Row {
                            Column {
                                Text("🎨")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x007AFF)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Appearance")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("AppearanceSettingsPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Power Saving
                        Row {
                            Column {
                                Text("🔋")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0xFF9500)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Power Saving")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text(if (this.powerSavingOn) { "On" } else { "Off" })
                                .fontSize(17)
                                .fontColor(0x8E8E93)
                                .margin(right: 6)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("PowerSavingSettingsPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Language
                        Row {
                            Column {
                                Text("🌐")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x5856D6)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Language")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text(this.currentLangName)
                                .fontSize(17)
                                .fontColor(0x8E8E93)
                                .margin(right: 6)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("LanguageSettingsPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Language Link Preview (t.me/setlanguage/xxx)
                        Row {
                            Column {
                                Text("🌐")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x5856D6)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Language Preview")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            setPendingLanguagePreviewIdentifier(if (this.currentLangName.toAsciiLower().contains("chinese")) { "zh-hans-raw" } else { "en" })
                            this.pageStack.pushPathByName("LanguageLinkPreviewPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Check for Updates (TUPDT-INT-1)
                        Row {
                            Column {
                                Text("📦")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x34C759)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Check for Updates")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("UpdateInfoPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Permissions (TPERM-INT-1)
                        Row {
                            Column {
                                Text("🔐")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x5856D6)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Permissions")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("PermissionPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Stickers
                        Row {
                            Column {
                                Text("😀")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0xFF9500)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Stickers and Emoji")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("StickersSettingsPage", "")
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16, top: 20)
                    }
                    
                    // ====================================================================
                    // TELEGRAM PREMIUM / MY STARS / BUSINESS / GIFT
                    // ====================================================================
                    if (this.showPremiumSection()) {
                    Column {
                        // Telegram Premium
                        Row {
                            Column {
                                Text("⭐")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x5856D6)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Telegram Premium")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("PremiumPage", "")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // My Stars
                        Row {
                            Column {
                                Text("⭐")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0xFFCC00)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("My Stars")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.showToastMsg("Stars feature coming soon")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Telegram Business
                        Row {
                            Column {
                                Text("💼")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x34C759)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Telegram Business")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.showToastMsg("Business feature coming soon")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Send a Gift
                        Row {
                            Column {
                                Text("🎁")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x34C759)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Send a Gift")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.showToastMsg("Gift feature coming soon")
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16, top: 20)
                    }
                    
                    // ====================================================================
                    // HELP — Ask a Question / FAQ / Features
                    // ====================================================================
                    if (this.showHelpSection()) {
                    Column {
                        // Ask a Question
                        Row {
                            Column {
                                Text("💬")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0xFFCC00)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Ask a Question")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.openUrl("https://t.me/BotFather")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Telegram FAQ
                        Row {
                            Column {
                                Text("❓")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x5856D6)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Telegram FAQ")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.openUrl("https://telegram.org/faq")
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 61)
                        
                        // Telegram Features
                        Row {
                            Column {
                                Text("💡")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0xFF9500)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Telegram Features")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.openUrl("https://telegram.org/blog")
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16, top: 20)
                    }
                    
                    // ====================================================================
                    // P7B-4: SYNC & BACKEND
                    // ====================================================================
                    if (this.showSettingsSection()) {
                    Column {
                        Row {
                            Column {
                                Text("⚙")
                                    .fontSize(14)
                            }
                            .width(29)
                            .height(29)
                            .borderRadius(7)
                            .backgroundColor(0x8E8E93)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .margin(right: 16)
                            
                            Text("Sync & Backend")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.pageStack.pushPathByName("SettingsBackendPage", "")
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16, top: 20)
                    }

                    // ====================================================================
                    // LOG OUT BUTTON
                    // ====================================================================
                    if (this.showSettingsSection()) {
                    Column {
                        Row {
                            Text("Log Out")
                                .fontSize(17)
                                .fontColor(0xFF3B30)
                                .layoutWeight(1)
                                .textAlign(TextAlign.Center)
                        }
                        .width(100.percent)
                        .height(44)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                        .onClick({ evt =>
                            this.showLogoutDialog = true
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16, top: 20)
                    }
                    
                    // Bottom spacing
                    Row { }
                        .height(40)
                }
                .width(100.percent)
            }
            .layoutWeight(1)
            .backgroundColor(0xF2F2F7)
            .scrollBar(BarState.Off)
            
            // ====================================================================
            // TOAST overlay
            // ====================================================================
            if (this.showToast) {
                Text(this.toastMessage)
                    .fontSize(15)
                    .fontColor(0xFFFFFF)
                    .backgroundColor(0xCC333333)
                    .padding(left: 20, right: 20, top: 10, bottom: 10)
                    .borderRadius(20)
                    .position(x: 0, y: 0)
                    .margin(top: 700)
                    .width(100.percent)
                    .textAlign(TextAlign.Center)
            }

            // ====================================================================
            // LOG OUT CONFIRMATION DIALOG (overlay)
            // ====================================================================
            if (this.showLogoutDialog) {
                Column {
                    // Semi-transparent backdrop
                    Column { }
                        .width(100.percent)
                        .layoutWeight(1)
                        .backgroundColor(0x66000000)
                        .onClick({ evt =>
                            this.showLogoutDialog = false
                        })
                    
                    // Dialog card
                    Column {
                        Text("Log Out")
                            .fontSize(17)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0x000000)
                            .margin(top: 20, bottom: 8)
                        
                        Text("Are you sure you want to log out?")
                            .fontSize(15)
                            .fontColor(0x8E8E93)
                            .margin(bottom: 20)
                        
                        Divider().color(0xE5E5EA).strokeWidth(1)
                        
                        Row {
                            Button("Cancel")
                                .layoutWeight(1)
                                .height(50)
                                .fontSize(17)
                                .fontColor(0x007AFF)
                                .backgroundColor(0x00000000)
                                .onClick({ evt =>
                                    this.showLogoutDialog = false
                                })
                            
                            Divider()
                                .vertical(true)
                                .color(0xE5E5EA)
                                .strokeWidth(1)
                                .height(50)
                            
                            Button("Log Out")
                                .layoutWeight(1)
                                .height(50)
                                .fontSize(17)
                                .fontWeight(FontWeight.Bold)
                                .fontColor(0xFF3B30)
                                .backgroundColor(0x00000000)
                                .onClick({ evt =>
                                    this.showLogoutDialog = false
                                    spawn {
                                        try {
                                            let authService = getRealAuthService()
                                            authService.logout()
                                            Hilog.info(0, "CjTelegram", "[SettingsPage] Logged out successfully")
                                            launch { this.isLoggedIn = false }
                                        } catch (e: Exception) {
                                            Hilog.info(0, "CjTelegram", "[SettingsPage] Logout failed: ${e}")
                                        }
                                    }
                                })
                        }
                    }
                    .width(300)
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(14)
                    .alignItems(HorizontalAlign.Center)
                    .margin(bottom: 200)
                }
                .width(100.percent)
                .height(100.percent)
                .justifyContent(FlexAlign.End)
                .alignItems(HorizontalAlign.Center)
                .position(x: 0, y: 0)
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xF2F2F7)
    }
}
