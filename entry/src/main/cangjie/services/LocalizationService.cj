package ohos_app_cangjie_entry.services

import std.collection.ArrayList
import ohos_app_cangjie_entry.models.LanguageInfo
import ohos_app_cangjie_entry.core.storage.{getAuthStorage, getI18n}

/**
 * LocalizationService — 本地化服务
 *
 * 对应 iOS TelegramEngine.Localization
 * 委托 LanguageSuggestionService + I18n + AuthStorage
 */
public func getLocalizationService(): LocalizationService {
    return LocalizationService()
}

public class LocalizationService {
    private let langSuggestion = getLanguageSuggestionService()

    public func fetchAvailableLanguages(): ArrayList<LanguageInfo> {
        return this.langSuggestion.getAvailableLanguages()
    }

    public func getCurrentLangCode(): String {
        return getAuthStorage().getLangCode()
    }

    public func applyLanguage(langCode: String): Bool {
        return this.langSuggestion.applyLanguage(langCode)
    }

    public func getTranslation(key: String): String {
        return getI18n().get(key)
    }
}
