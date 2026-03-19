package ohos_app_cangjie_entry.services

import std.collection.ArrayList

/**
 * 主题列表结果
 */
public class ThemesResult {
    public var hash: Int64 = 0
}

/**
 * 壁纸列表结果
 */
public class WallPapersResult {
    public var hash: Int64 = 0
}

/**
 * ThemesEngineService — 主题引擎服务
 *
 * 对应 iOS TelegramEngine.Themes
 */
public func getThemesEngineService(): ThemesEngineService {
    return ThemesEngineService()
}

public class ThemesEngineService {
    public func getThemes(format: String, hash: Int64): ThemesResult {
        return ThemesResult()
    }

    public func installTheme(dark: Bool, baseTheme: Int32): Bool {
        return true
    }

    public func getWallPapers(hash: Int64): WallPapersResult {
        return WallPapersResult()
    }
}
