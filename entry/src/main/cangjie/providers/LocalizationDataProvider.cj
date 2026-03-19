package ohos_app_cangjie_entry.providers

import std.collection.ArrayList
import ohos_app_cangjie_entry.models.LanguageInfo
import ohos_app_cangjie_entry.services.getLocalizationService

/**
 * LocalizationDataProvider — 本地化数据接口
 *
 * 对应 iOS TelegramEngine.Localization 的 UI 适配层
 * 将 LocalizationService 的数据转为 UI 可用的格式
 *
 * 职责：
 * - 提供可用语言列表
 * - 提供当前语言代码
 * - 应用语言切换
 * - 按 key 获取翻译
 */
public class LocalizationDataProvider {
    private let localizationService = getLocalizationService()

    /**
     * 获取可用语言列表
     */
    public func getAvailableLanguages(): ArrayList<LanguageInfo> {
        return this.localizationService.fetchAvailableLanguages()
    }

    /**
     * 获取当前语言代码
     */
    public func getCurrentLangCode(): String {
        return this.localizationService.getCurrentLangCode()
    }

    /**
     * 应用语言
     */
    public func applyLanguage(langCode: String): Bool {
        return this.localizationService.applyLanguage(langCode)
    }

    /**
     * 按 key 获取翻译
     */
    public func getTranslation(key: String): String {
        return this.localizationService.getTranslation(key)
    }
}
