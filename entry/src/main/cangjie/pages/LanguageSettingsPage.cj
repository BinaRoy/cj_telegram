package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import std.sync.*
import ohos_app_cangjie_entry.core.mtproto.{getMTProtoClient, LangpackGetLanguages, LangpackGetStrings, TLDeserializer}
import ohos_app_cangjie_entry.core.storage.{getAuthStorage, getI18n}
import std.collection.HashMap

/**
 * Language Settings (Phase T4.8 — Real API)
 * 
 * Uses langpack.getLanguages to get available languages from the server.
 * 
 * LangPackLanguage#eeca5ce3:
 *   flags:# official:flags.0?true rtl:flags.2?true beta:flags.3?true
 *   name:string native_name:string lang_code:string
 *   base_lang_code:flags.1?string plural_code:string
 *   strings_count:int translated_count:int translations_url:string
 */
@Component
public class LanguageSettingsPage {
    @Consume var pageStack: NavPathStack
    @State var selectedLanguage: String = "en"
    @State var languages: ArrayList<LanguageInfo> = ArrayList<LanguageInfo>()
    @State var isLoading: Bool = true
    @State var searchKeyword: String = ""
    @State var statusMessage: String = ""

    protected override func aboutToAppear(): Unit {
        let storage = getAuthStorage()
        this.selectedLanguage = storage.getLangCode()
        this.loadLanguages()
    }
    
    private func loadLanguages(): Unit {
        let _ = spawn {
            var parsed: ArrayList<LanguageInfo> = ArrayList<LanguageInfo>()
            try {
                let client = getMTProtoClient()
                let req = LangpackGetLanguages()
                req.langCode = ""
                let data = client.sendRequest(req.toBytes())
                if (data.size > 8) {
                    parsed = this.parseLanguages(data)
                    Hilog.info(0, "CjTelegram", "[LanguageSettings] Loaded ${parsed.size} languages")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[LanguageSettings] Error loading: ${e}")
            }
            if (parsed.isEmpty()) {
                this.addDefaultLanguagesTo(parsed)
            }
            let langList = parsed
            launch {
                this.languages = langList
                this.isLoading = false
            }
        }
    }
    
    private func parseLanguages(data: Array<Byte>): ArrayList<LanguageInfo> {
        let result = ArrayList<LanguageInfo>()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        
        // Vector<LangPackLanguage>
        if (constructor != 0x1cb5c415) {
            Hilog.info(0, "CjTelegram", "[LanguageSettings] Unexpected constructor: ${constructor}")
            return result
        }
        
        let count = d.readInt32()
        Hilog.info(0, "CjTelegram", "[LanguageSettings] Parsing ${count} languages")
        
        var i: Int32 = 0
        while (i < count) {
            try {
                let langConst = d.readUInt32()
                // langPackLanguage#eeca5ce3
                if (langConst == 0xeeca5ce3) {
                    let flags = d.readInt32()
                    let name = d.readString()
                    let nativeName = d.readString()
                    let langCode = d.readString()
                    if ((flags & 2) != 0) { let _ = d.readString() }  // base_lang_code
                    let _ = d.readString()  // plural_code
                    let _ = d.readInt32()   // strings_count
                    let _ = d.readInt32()   // translated_count
                    let _ = d.readString()  // translations_url
                    
                    let info = LanguageInfo()
                    info.name = name
                    info.nativeName = nativeName
                    info.langCode = langCode
                    info.isOfficial = (flags & 1) != 0
                    result.add(info)
                }
            } catch (_e: Exception) {
                break
            }
            i = i + 1
        }
        
        return result
    }
    
    private func addDefaultLanguages(): Unit {
        this.addDefaultLanguagesTo(this.languages)
    }

    private func addDefaultLanguagesTo(target: ArrayList<LanguageInfo>): Unit {
        let defaults = [
            ("English", "English", "en"),
            ("Chinese (Simplified)", "简体中文", "zh-hans-raw"),
            ("Japanese", "日本語", "ja-raw"),
            ("Korean", "한국어", "ko"),
            ("German", "Deutsch", "de"),
            ("Spanish", "Español", "es"),
            ("French", "Français", "fr"),
            ("Italian", "Italiano", "it"),
            ("Portuguese", "Português", "pt-br"),
            ("Russian", "Русский", "ru")
        ]
        for (item in defaults) {
            let info = LanguageInfo()
            info.name = item[0]
            info.nativeName = item[1]
            info.langCode = item[2]
            info.isOfficial = true
            target.add(info)
        }
    }
    
    private func selectLanguage(langCode: String): Unit {
        if (langCode == this.selectedLanguage) { return }
        this.selectedLanguage = langCode
        this.statusMessage = "Applying..."

        // Persist the selection
        let storage = getAuthStorage()
        storage.saveLangCode(langCode)

        let i18n = getI18n()
        i18n.langCode = langCode

        // If English, just reset to defaults
        if (langCode == "en") {
            i18n.loadDefaults()
            this.statusMessage = "Language set to English"
            Hilog.info(0, "CjTelegram", "[LanguageSettings] Set to English (defaults)")
            return
        }

        // Fetch translated strings from Telegram server
        let _ = spawn {
            var msg: String = "Language set (no strings returned)"
            try {
                let client = getMTProtoClient()
                let req = LangpackGetStrings()
                req.langPack = "android"
                req.langCode = langCode
                let keys = req.keys
                keys.add("Settings")
                keys.add("Contacts")
                keys.add("Calls")
                keys.add("SavedMessages")
                keys.add("Devices")
                keys.add("ChatFolders")
                keys.add("NotificationsAndSounds")
                keys.add("PrivacyAndSecurity")
                keys.add("DataAndStorage")
                keys.add("Appearance")
                keys.add("Language")
                keys.add("LogOut")
                keys.add("Chats")
                keys.add("Search")
                keys.add("Message")
                keys.add("Send")
                keys.add("Photo")
                keys.add("Video")
                keys.add("File")
                keys.add("Done")
                keys.add("Cancel")
                keys.add("Save")
                keys.add("Delete")
                keys.add("Edit")
                keys.add("OK")
                keys.add("Loading")
                keys.add("Back")
                keys.add("SendMessage")
                keys.add("Call")
                keys.add("VideoCall")
                keys.add("BlockUser")
                keys.add("UnblockUser")
                keys.add("Premium")
                let data = client.sendRequest(req.toBytes())
                if (data.size > 8) {
                    let map = this.parseLangPackStrings(data)
                    if (map.size > 0) {
                        this.applyTranslationMap(map)
                        msg = "Applied ${map.size} translations"
                        Hilog.info(0, "CjTelegram", "[LanguageSettings] Applied ${map.size} strings for ${langCode}")
                    } else {
                        msg = "Language set (no strings returned)"
                    }
                } else {
                    msg = "Language set (server returned empty)"
                }
            } catch (e: Exception) {
                msg = "Language saved (offline)"
                Hilog.info(0, "CjTelegram", "[LanguageSettings] Error fetching strings: ${e}")
            }
            let statusMsg = msg
            launch { this.statusMessage = statusMsg }
        }
    }

    private func parseLangPackStrings(data: Array<Byte>): HashMap<String, String> {
        let result = HashMap<String, String>()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor != 0x1cb5c415) {
            return result
        }
        let count = d.readInt32()
        var i: Int32 = 0
        while (i < count) {
            try {
                let strConst = d.readUInt32()
                match (strConst) {
                    case 0xcad181f6 =>
                        // langPackString#cad181f6 key:string value:string
                        let key = d.readString()
                        let value = d.readString()
                        result[key] = value
                    case 0x6c47ac9f =>
                        // langPackStringPluralized#6c47ac9f flags:# key:string
                        let flags = d.readInt32()
                        let key = d.readString()
                        if ((flags & 1) != 0) { let _ = d.readString() }
                        if ((flags & 2) != 0) { let _ = d.readString() }
                        if ((flags & 4) != 0) { let _ = d.readString() }
                        if ((flags & 8) != 0) { let _ = d.readString() }
                        if ((flags & 16) != 0) { let _ = d.readString() }
                        let other = d.readString()
                        result[key] = other
                    case 0x2979eeb2 =>
                        // langPackStringDeleted#2979eeb2 key:string
                        let _ = d.readString()
                    case _ =>
                        break
                }
            } catch (_e: Exception) {
                break
            }
            i = i + 1
        }
        return result
    }

    private func applyTranslationMap(map: HashMap<String, String>): Unit {
        let i18n = getI18n()
        // Map Telegram server keys to our i18n keys
        let mapping = HashMap<String, String>()
        mapping["Settings"] = "Settings.Title"
        mapping["Contacts"] = "Contacts.Title"
        mapping["Calls"] = "Tabs.Calls"
        mapping["Chats"] = "Tabs.Chats"
        mapping["SavedMessages"] = "Settings.SavedMessages"
        mapping["Devices"] = "Settings.Devices"
        mapping["ChatFolders"] = "Settings.ChatFolders"
        mapping["NotificationsAndSounds"] = "Settings.Notifications"
        mapping["PrivacyAndSecurity"] = "Settings.Privacy"
        mapping["DataAndStorage"] = "Settings.DataStorage"
        mapping["Appearance"] = "Settings.Appearance"
        mapping["Language"] = "Settings.Language"
        mapping["LogOut"] = "Settings.Logout"
        mapping["Search"] = "Common.Search"
        mapping["Message"] = "ChatRoom.TypeMessage"
        mapping["Send"] = "ChatRoom.Send"
        mapping["Photo"] = "ChatRoom.Photo"
        mapping["Video"] = "ChatRoom.Video"
        mapping["File"] = "ChatRoom.File"
        mapping["Done"] = "Common.Done"
        mapping["Cancel"] = "Common.Cancel"
        mapping["Save"] = "Common.Save"
        mapping["Delete"] = "Common.Delete"
        mapping["Edit"] = "Common.Edit"
        mapping["OK"] = "Common.OK"
        mapping["Loading"] = "Common.Loading"
        mapping["Back"] = "Common.Back"
        mapping["SendMessage"] = "Profile.SendMessage"
        mapping["Call"] = "Profile.Call"
        mapping["VideoCall"] = "Profile.VideoCall"
        mapping["BlockUser"] = "Profile.Block"
        mapping["UnblockUser"] = "Profile.Unblock"

        let translated = HashMap<String, String>()
        for ((serverKey, value) in map) {
            if (mapping.contains(serverKey)) {
                let i18nKey = mapping[serverKey]
                translated[i18nKey] = value
            } else {
                translated[serverKey] = value
            }
        }
        i18n.applyStrings(translated)
    }

    private func getFilteredLanguages(): ArrayList<LanguageInfoEntry> {
        let result = ArrayList<LanguageInfoEntry>()
        for (lang in this.languages) {
            if (this.searchKeyword.size > 0) {
                let kw = this.searchKeyword
                if (!lang.name.contains(kw) && !lang.nativeName.contains(kw) && !lang.langCode.contains(kw)) {
                    continue
                }
            }
            result.add(LanguageInfoEntry(lang))
        }
        return result
    }
    
    public func build() {
        NavDestination() {
            Column {
                // Navigation bar
                Row {
                    Text("← Back")
                        .fontSize(17)
                        .fontColor(0x317AFF)
                        .onClick({ evt => this.pageStack.pop() })
                    Blank()
                    Text("Language")
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                    Blank()
                    Row {}.width(60)
                }
                .width(100.percent)
                .height(56)
                .padding(left: 8, right: 8)
                .backgroundColor(0xFFFFFF)
                .alignItems(VerticalAlign.Center)

                // Search box
                Row {
                    TextInput(placeholder: "Search")
                        .layoutWeight(1)
                        .height(36)
                        .fontSize(15)
                        .backgroundColor(0xE5E5EA)
                        .borderRadius(10)
                        .padding(left: 12, right: 12)
                        .onChange({ value: String =>
                            this.searchKeyword = value
                        })
                }
                .width(100.percent)
                .padding(left: 16, right: 16, top: 8, bottom: 8)
                .backgroundColor(0xFFFFFF)

                if (this.statusMessage.size > 0) {
                    Text(this.statusMessage)
                        .fontSize(13)
                        .fontColor(0x34C759)
                        .padding(left: 16, top: 4, bottom: 4)
                        .width(100.percent)
                        .backgroundColor(0xFFFFFF)
                }

                if (this.isLoading) {
                    Column {
                        LoadingProgress().width(32).height(32)
                        Text("Loading languages...")
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .margin(top: 8)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                } else {
                    List {
                        ForEach(this.getFilteredLanguages(), { entry: LanguageInfoEntry, idx: Int64 =>
                            ListItem {
                                Row {
                                    Column {
                                        Text(entry.lang.nativeName)
                                            .fontSize(17)
                                            .fontColor(0x000000)
                                        Text(entry.lang.name)
                                            .fontSize(13)
                                            .fontColor(0x8E8E93)
                                            .margin(top: 2)
                                    }
                                    .alignItems(HorizontalAlign.Start)
                                    .layoutWeight(1)

                                    if (this.selectedLanguage == entry.lang.langCode) {
                                        Text("✓")
                                            .fontSize(20)
                                            .fontColor(0x317AFF)
                                    }
                                }
                                .width(100.percent)
                                .height(60)
                                .padding(left: 16, right: 16)
                                .alignItems(VerticalAlign.Center)
                                .onClick({ evt =>
                                    this.selectLanguage(entry.lang.langCode)
                                })
                            }
                        })
                    }
                    .layoutWeight(1)
                    .backgroundColor(0xFFFFFF)
                    .divider(ListDividerOptions(strokeWidth: 1, color: 0xF0F0F0, startMargin: 16, endMargin: 0))
                }
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xF2F2F7)
        }
        .hideTitleBar(true)
    }
}

public class LanguageInfo {
    public var name: String = ""
    public var nativeName: String = ""
    public var langCode: String = ""
    public var isOfficial: Bool = false
    
    public init() {}
}

public class LanguageInfoEntry <: ToString {
    public let lang: LanguageInfo
    
    public init(l: LanguageInfo) {
        this.lang = l
    }
    
    public func toString(): String {
        return this.lang.langCode
    }
}
