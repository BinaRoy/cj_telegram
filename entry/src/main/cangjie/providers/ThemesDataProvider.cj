package ohos_app_cangjie_entry.providers

import ohos_app_cangjie_entry.services.{getThemesEngineService, ThemesResult, WallPapersResult}

/**
 * ThemesDataProvider — 主题数据提供层
 *
 * 对应 iOS TelegramEngine.Themes 的 UI 适配层
 * 职责：
 * - 将 ThemesEngineService 的 API 数据转为 UI 可用的 ViewModel
 * - 为外观设置、主题选择等页面提供统一的数据访问接口
 * - 委托 ThemesEngineService 执行 TL 调用
 */
public class ThemesDataProvider {
    private let engine = getThemesEngineService()

    // ==================== 云端主题 ====================

    /**
     * 获取云端主题列表（供 UI 显示）
     * @param format 主题格式，默认 "android"
     * @param hash 缓存 hash，0 表示强制刷新
     */
    public func getThemes(format: String, hash: Int64): ThemesResult {
        return this.engine.getThemes(format, hash)
    }

    /**
     * 获取云端主题列表（使用默认 format）
     */
    public func getThemes(hash: Int64): ThemesResult {
        return this.engine.getThemes("android", hash)
    }

    /**
     * 强制刷新主题列表
     */
    public func refreshThemes(): ThemesResult {
        return this.engine.getThemes("android", 0)
    }

    // ==================== 主题安装 ====================

    /**
     * 安装云端主题（设置深色/浅色模式）
     * @param dark true=深色, false=浅色
     * @param baseTheme 0=classic, 1=day, 2=night, 3=tinted, 4=arctic
     * @return 是否成功
     */
    public func installTheme(dark: Bool, baseTheme: Int32): Bool {
        return this.engine.installTheme(dark, baseTheme)
    }

    /**
     * 安装浅色主题
     */
    public func installLightTheme(): Bool {
        return this.engine.installTheme(false, 1)
    }

    /**
     * 安装深色主题
     */
    public func installDarkTheme(): Bool {
        return this.engine.installTheme(true, 2)
    }

    // ==================== 壁纸 ====================

    /**
     * 获取可用壁纸列表（供 UI 显示）
     * @param hash 缓存 hash，0 表示强制刷新
     */
    public func getWallPapers(hash: Int64): WallPapersResult {
        return this.engine.getWallPapers(hash)
    }

    /**
     * 强制刷新壁纸列表
     */
    public func refreshWallPapers(): WallPapersResult {
        return this.engine.getWallPapers(0)
    }
}
