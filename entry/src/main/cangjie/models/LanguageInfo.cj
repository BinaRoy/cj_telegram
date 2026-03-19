package ohos_app_cangjie_entry.models

/**
 * Language info from langpack.getLanguages (LangPackLanguage)
 * Shared by LanguageSettingsPage and LanguageSuggestionService
 */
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
