package ohos_app_cangjie_entry.services

/**
 * WallpaperBackgroundService — 壁纸背景数据层
 *
 * 对应 iOS WallpaperBackgroundNode 的数据接口。
 * 委托 TelegramCoreSettingsService 实现，提供统一 API。
 *
 * 注意：壁纸选择 UI 在 AppearanceSettingsPage，本 Service 不负责选择逻辑。
 */
private var _wallpaperBackgroundServiceInstance: Option<WallpaperBackgroundService> = None

public func getWallpaperBackgroundService(): WallpaperBackgroundService {
    match (_wallpaperBackgroundServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = WallpaperBackgroundService()
            _wallpaperBackgroundServiceInstance = Some(inst)
            return inst
    }
}

public class WallpaperBackgroundService {
    /**
     * 验证壁纸文件存在且有效，返回可用于 Image 的 URI。
     */
    public func getVerifiedImageUri(): String {
        return getTelegramCoreSettingsService().getVerifiedChatBackgroundUri()
    }

    /**
     * 获取默认背景色（无壁纸时使用）
     */
    public func getFallbackColor(): UInt32 {
        return getTelegramCoreSettingsService().getChatBackgroundFallbackColor()
    }

    /**
     * 是否使用自定义壁纸
     */
    public func isUsingCustomWallpaper(): Bool {
        return getTelegramCoreSettingsService().getChatBackground().size > 0
    }
}
