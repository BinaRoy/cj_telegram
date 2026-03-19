package ohos_app_cangjie_entry.core.storage

import kit.PerformanceAnalysisKit.Hilog

/**
 * Global AppTheme singleton — provides current theme colors, font size, and animation setting.
 *
 * Initialized once at app launch from AuthStorage, then updated live when the user
 * changes settings in AppearanceSettingsPage.
 *
 * Other pages read values via the top-level helper functions:
 *   getAppThemeBackground(), getAppThemeTextColor(), getAppThemeFontSize(), isAppAnimationEnabled()
 */
public class AppTheme {
    // Theme: 0 = light, 1 = dark, 2 = system (treated as light for now)
    public var theme: Int32 = 0
    public var textSize: Int32 = 16
    public var animationEnabled: Bool = true
    public var powerSavingEnabled: Bool = false
    // "" = default, non-empty = custom file path
    public var chatBackgroundPath: String = ""
    // Filesystem path of the extracted default rawfile background
    public var defaultChatBgPath: String = ""

    // Derived colors
    public var backgroundColor: UInt32 = 0xF2F2F7
    public var cardColor: UInt32 = 0xFFFFFF
    public var textColor: UInt32 = 0x000000
    public var secondaryTextColor: UInt32 = 0x8E8E93
    public var accentColor: UInt32 = 0x317AFF
    public var dividerColor: UInt32 = 0xE5E5EA
    public var bubbleOutColor: UInt32 = 0xE8F5E9
    public var bubbleInColor: UInt32 = 0xF0F0F0
    public var navBarColor: UInt32 = 0xFFFFFF

    public func applyTheme(t: Int32): Unit {
        this.theme = t
        if (t == 1) {
            // Dark
            this.backgroundColor = 0x1C1C1E
            this.cardColor = 0x2C2C2E
            this.textColor = 0xFFFFFF
            this.secondaryTextColor = 0xAEAEB2
            this.accentColor = 0x0A84FF
            this.dividerColor = 0x38383A
            this.bubbleOutColor = 0x2C5E30
            this.bubbleInColor = 0x3A3A3C
            this.navBarColor = 0x1C1C1E
        } else {
            // Light (0) or System (2) — default to light
            this.backgroundColor = 0xF2F2F7
            this.cardColor = 0xFFFFFF
            this.textColor = 0x000000
            this.secondaryTextColor = 0x8E8E93
            this.accentColor = 0x317AFF
            this.dividerColor = 0xE5E5EA
            this.bubbleOutColor = 0xE8F5E9
            this.bubbleInColor = 0xF0F0F0
            this.navBarColor = 0xFFFFFF
        }
    }
}

// ==================== Global singleton ====================

var _appTheme: AppTheme = AppTheme()

public func getAppTheme(): AppTheme {
    return _appTheme
}

/**
 * Called once at app startup (from MainTabPage.aboutToAppear) to restore persisted settings.
 */
public func initAppTheme(): Unit {
    let storage = getAuthStorage()
    let theme = storage.getAppearanceTheme()
    let textSize = storage.getAppearanceTextSize()
    let anim = storage.getAnimationEnabled()

    _appTheme.textSize = textSize
    _appTheme.animationEnabled = anim
    _appTheme.powerSavingEnabled = storage.getPowerSaving()
    _appTheme.applyTheme(theme)

    _appTheme.chatBackgroundPath = storage.getChatBackground()

    Hilog.info(0, "CjTelegram", "[AppTheme] Initialized: theme=${theme}, textSize=${textSize}, anim=${anim}")
}

// ==================== Convenience accessors ====================

public func getAppThemeBackground(): UInt32 {
    return _appTheme.backgroundColor
}

public func getAppThemeCardColor(): UInt32 {
    return _appTheme.cardColor
}

public func getAppThemeTextColor(): UInt32 {
    return _appTheme.textColor
}

public func getAppThemeSecondaryTextColor(): UInt32 {
    return _appTheme.secondaryTextColor
}

public func getAppThemeAccentColor(): UInt32 {
    return _appTheme.accentColor
}

public func getAppThemeDividerColor(): UInt32 {
    return _appTheme.dividerColor
}

public func getAppThemeFontSize(): Int32 {
    return _appTheme.textSize
}

public func isAppAnimationEnabled(): Bool {
    return _appTheme.animationEnabled
}

public func getChatBgCustomPath(): String {
    return _appTheme.chatBackgroundPath
}

public func isDefaultChatBg(): Bool {
    return _appTheme.chatBackgroundPath.size == 0
}

public func getChatBgDisplayPath(): String {
    if (_appTheme.chatBackgroundPath.size > 0) {
        return _appTheme.chatBackgroundPath
    }
    return _appTheme.defaultChatBgPath
}

public func setDefaultChatBgPath(path: String): Unit {
    _appTheme.defaultChatBgPath = path
}
