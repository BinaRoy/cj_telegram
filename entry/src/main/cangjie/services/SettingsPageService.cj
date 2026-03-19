package ohos_app_cangjie_entry.services

/**
 * SettingsPageService — Minimal supplementary service for Settings hub UI
 *
 * Provides settings-specific display helpers used by SettingsPage and sub-pages.
 * Data layer is handled by TelegramCoreSettingsService and AuthStorage.
 */
public class SettingsPageService {

    /**
     * Returns display name for a language code (e.g. "en" -> "English").
     */
    public func getLangDisplayName(code: String): String {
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
}

private var _settingsPageServiceInstance: Option<SettingsPageService> = None

public func getSettingsPageService(): SettingsPageService {
    match (_settingsPageServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = SettingsPageService()
            _settingsPageServiceInstance = Some(inst)
            return inst
    }
}
