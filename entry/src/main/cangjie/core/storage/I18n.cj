package ohos_app_cangjie_entry.core.storage

import std.collection.HashMap
import kit.PerformanceAnalysisKit.Hilog

/**
 * Global internationalisation singleton.
 *
 * Holds a key→value translation map loaded from langpack.getStrings.
 * Access translations with  tr("Settings.Title")  which falls back to the key itself.
 *
 * Builtin English defaults are populated on init so the UI always has text.
 */
public class I18nManager {
    public var langCode: String = "en"
    public var strings: HashMap<String, String> = HashMap<String, String>()

    public init() {
        this.loadDefaults()
    }

    /**
     * Populate English defaults for the most common UI strings.
     */
    public func loadDefaults(): Unit {
        let d = this.strings
        // Tabs
        d["Tabs.Contacts"] = "Contacts"
        d["Tabs.Calls"] = "Calls"
        d["Tabs.Chats"] = "Chats"
        d["Tabs.Settings"] = "Settings"
        // Settings page
        d["Settings.Title"] = "Settings"
        d["Settings.EditProfile"] = "Edit Profile"
        d["Settings.SavedMessages"] = "Saved Messages"
        d["Settings.Devices"] = "Devices"
        d["Settings.ChatFolders"] = "Chat Folders"
        d["Settings.Notifications"] = "Notifications and Sounds"
        d["Settings.Privacy"] = "Privacy and Security"
        d["Settings.DataStorage"] = "Data and Storage"
        d["Settings.Appearance"] = "Appearance"
        d["Settings.Language"] = "Language"
        d["Settings.Premium"] = "Telegram Premium"
        d["Settings.Logout"] = "Log Out"
        // Chat list
        d["ChatList.Title"] = "Chats"
        d["ChatList.Search"] = "Search"
        d["ChatList.NoChats"] = "No chats yet"
        // Chat room
        d["ChatRoom.TypeMessage"] = "Message"
        d["ChatRoom.Send"] = "Send"
        d["ChatRoom.Photo"] = "Photo"
        d["ChatRoom.Video"] = "Video"
        d["ChatRoom.File"] = "File"
        d["ChatRoom.Location"] = "Location"
        d["ChatRoom.Contact"] = "Contact"
        // Profile
        d["Profile.SendMessage"] = "Send Message"
        d["Profile.Call"] = "Call"
        d["Profile.VideoCall"] = "Video Call"
        d["Profile.Block"] = "Block User"
        d["Profile.Unblock"] = "Unblock User"
        // Common
        d["Common.Done"] = "Done"
        d["Common.Cancel"] = "Cancel"
        d["Common.Save"] = "Save"
        d["Common.Delete"] = "Delete"
        d["Common.Edit"] = "Edit"
        d["Common.Back"] = "Back"
        d["Common.OK"] = "OK"
        d["Common.Loading"] = "Loading..."
        d["Common.Search"] = "Search"
        // Language
        d["Language.Title"] = "Language"
        d["Language.Applied"] = "Language applied"
        // Contacts
        d["Contacts.Title"] = "Contacts"
    }

    /**
     * Apply a batch of key→value translations (from server response).
     */
    public func applyStrings(map: HashMap<String, String>): Unit {
        for ((k, v) in map) {
            this.strings[k] = v
        }
        Hilog.info(0, "CjTelegram", "[I18n] Applied ${map.size} translated strings for lang=${this.langCode}")
    }

    public func get(key: String): String {
        if (this.strings.contains(key)) {
            return this.strings[key]
        }
        return key
    }
}

// ==================== Global singleton ====================

var _i18n: I18nManager = I18nManager()

public func getI18n(): I18nManager {
    return _i18n
}

/**
 * Shorthand translation function.
 * Usage:  tr("Settings.Title")  →  "Settings" (or translated value)
 */
public func tr(key: String): String {
    return _i18n.get(key)
}

/**
 * Called at app startup to restore persisted language code.
 */
public func initI18n(): Unit {
    let storage = getAuthStorage()
    let code = storage.getLangCode()
    _i18n.langCode = code
    Hilog.info(0, "CjTelegram", "[I18n] Initialized with langCode=${code}")
}
