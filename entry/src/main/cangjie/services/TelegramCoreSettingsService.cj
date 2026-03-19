package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import kit.CoreFileKit.*
import ohos_app_cangjie_entry.core.storage.{getAuthStorage, getAppTheme, getChatBgDisplayPath}
import ohos_app_cangjie_entry.core.mtproto.{
    getMTProtoClient,
    AccountGetNotifySettings,
    AccountUpdateNotifySettings,
    TLDeserializer,
    TLConstructors
}

/**
 * TelegramCoreSettingsService — 设置数据层核心服务
 *
 * 对应 iOS TelegramCore/Sources/Settings 的核心逻辑
 * 职责：
 * - 账户设置：隐私、通知偏好（全局 users/chats/broadcasts）
 * - 应用偏好：外观（主题、字体、聊天壁纸）、下载、语言等
 * - 本地读写 via AuthStorage
 * - 与服务器同步 via TL 方法（account.getNotifySettings, account.updateNotifySettings）
 */
private var _telegramCoreSettingsServiceInstance: Option<TelegramCoreSettingsService> = None

public func getTelegramCoreSettingsService(): TelegramCoreSettingsService {
    match (_telegramCoreSettingsServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = TelegramCoreSettingsService()
            _telegramCoreSettingsServiceInstance = Some(inst)
            return inst
    }
}

/**
 * 全局通知设置数据（users/chats/broadcasts）
 */
public class GlobalNotifySettingsData {
    public var showPreviews: Bool = true
    public var silent: Bool = false
    public var muteUntil: Int32 = 0
    public var isMuted: Bool = false
}

public class TelegramCoreSettingsService {
    private let storage = getAuthStorage()

    // ==================== 外观设置（本地 AuthStorage） ====================

    public func getAppearanceTheme(): Int32 {
        return this.storage.getAppearanceTheme()
    }

    public func saveAppearanceTheme(theme: Int32): Unit {
        this.storage.saveAppearanceTheme(theme)
        let appTheme = getAppTheme()
        appTheme.applyTheme(theme)
        Hilog.info(0, "CjTelegram", "[TelegramCoreSettings] Saved theme: ${theme}")
    }

    public func getAppearanceTextSize(): Int32 {
        return this.storage.getAppearanceTextSize()
    }

    public func saveAppearanceTextSize(size: Int32): Unit {
        this.storage.saveAppearanceTextSize(size)
        let appTheme = getAppTheme()
        appTheme.textSize = size
        Hilog.info(0, "CjTelegram", "[TelegramCoreSettings] Saved textSize: ${size}")
    }

    public func getChatBackground(): String {
        return this.storage.getChatBackground()
    }

    public func saveChatBackground(path: String): Unit {
        this.storage.saveChatBackground(path)
        let appTheme = getAppTheme()
        appTheme.chatBackgroundPath = path
        Hilog.info(0, "CjTelegram", "[TelegramCoreSettings] Saved chat background: ${path}")
    }

    /**
     * 验证壁纸文件存在且有效，返回可用于 Image 的 URI。
     * 对应 WallpaperBackgroundNode 的显示逻辑。
     */
    public func getVerifiedChatBackgroundUri(): String {
        let path = getChatBgDisplayPath()
        if (path.size == 0) { return "" }
        try {
            let exists = FileIo.access(path)
            if (exists) {
                let st = FileIo.stat(path)
                if (st.size > 1000) {
                    return "file://" + path
                }
            }
        } catch (_e: Exception) {}
        return ""
    }

    /**
     * 默认聊天背景色（无壁纸时使用）
     */
    public func getChatBackgroundFallbackColor(): UInt32 {
        return 0xE8E6DF
    }

    public func getAnimationEnabled(): Bool {
        return this.storage.getAnimationEnabled()
    }

    public func saveAnimationEnabled(enabled: Bool): Unit {
        this.storage.saveAnimationEnabled(enabled)
        let appTheme = getAppTheme()
        appTheme.animationEnabled = enabled
        Hilog.info(0, "CjTelegram", "[TelegramCoreSettings] Saved animation: ${enabled}")
    }

    // ==================== 语言设置（本地 AuthStorage） ====================

    public func getLangCode(): String {
        return this.storage.getLangCode()
    }

    public func saveLangCode(code: String): Unit {
        this.storage.saveLangCode(code)
        Hilog.info(0, "CjTelegram", "[TelegramCoreSettings] Saved langCode: ${code}")
    }

    // ==================== 下载设置（本地 AuthStorage） ====================

    public func getDownloadPhotos(): Bool {
        return this.storage.getDownloadPhotos()
    }

    public func saveDownloadPhotos(enabled: Bool): Unit {
        this.storage.saveDownloadPhotos(enabled)
    }

    public func getDownloadVideos(): Bool {
        return this.storage.getDownloadVideos()
    }

    public func saveDownloadVideos(enabled: Bool): Unit {
        this.storage.saveDownloadVideos(enabled)
    }

    public func getDownloadFiles(): Bool {
        return this.storage.getDownloadFiles()
    }

    public func saveDownloadFiles(enabled: Bool): Unit {
        this.storage.saveDownloadFiles(enabled)
    }

    public func getSaveToGallery(): Bool {
        return this.storage.getSaveToGallery()
    }

    public func saveSaveToGallery(enabled: Bool): Unit {
        this.storage.saveSaveToGallery(enabled)
    }

    public func getDataSaving(): Bool {
        return this.storage.getDataSaving()
    }

    public func saveDataSaving(enabled: Bool): Unit {
        this.storage.saveDataSaving(enabled)
    }

    // ==================== 其他本地设置 ====================

    public func getArchiveKeepUnmuted(): Bool {
        return this.storage.getArchiveKeepUnmuted()
    }

    public func saveArchiveKeepUnmuted(enabled: Bool): Unit {
        this.storage.saveArchiveKeepUnmuted(enabled)
    }

    public func getPowerSaving(): Bool {
        return this.storage.getPowerSaving()
    }

    public func savePowerSaving(enabled: Bool): Unit {
        this.storage.savePowerSaving(enabled)
    }

    // ==================== 全局通知设置（服务器同步） ====================

    /**
     * 获取指定类型的全局通知设置（account.getNotifySettings）
     * @param peerType "users" | "chats" | "broadcasts"
     */
    public func getGlobalNotifySettings(peerType: String): GlobalNotifySettingsData {
        let result = GlobalNotifySettingsData()
        try {
            let client = getMTProtoClient()
            let req = AccountGetNotifySettings()
            req.peerType = peerType
            let data = client.sendRequest(req.toBytes())
            this.parsePeerNotifySettings(data, result)
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[TelegramCoreSettings] getGlobalNotifySettings error: ${e}")
        }
        return result
    }

    /**
     * 更新指定类型的全局通知设置（account.updateNotifySettings）
     * @param peerType "users" | "chats" | "broadcasts"
     * @param muteUntil 0=取消静音, 2147483647=永久静音, 其他=静音至该 Unix 时间戳
     */
    public func updateGlobalNotifySettings(peerType: String, muteUntil: Int32, showPreviews: Bool, silent: Bool): Bool {
        try {
            let client = getMTProtoClient()
            let req = AccountUpdateNotifySettings()
            req.peerType = peerType
            req.muteUntil = muteUntil
            req.showPreviews = showPreviews
            req.silent = silent
            let responseData = client.sendRequest(req.toBytes())
            if (responseData.size >= 4) {
                let d = TLDeserializer(responseData)
                let ctor = d.readUInt32()
                if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                    let errorCode = d.readInt32()
                    let errorMsg = d.readString()
                    Hilog.info(0, "CjTelegram", "[TelegramCoreSettings] updateGlobalNotifySettings error: ${errorCode} ${errorMsg}")
                    return false
                }
                Hilog.info(0, "CjTelegram", "[TelegramCoreSettings] Updated global notify for ${peerType}: muteUntil=${muteUntil}")
                return true
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[TelegramCoreSettings] updateGlobalNotifySettings exception: ${e}")
        }
        return false
    }

    private func parsePeerNotifySettings(data: Array<Byte>, out: GlobalNotifySettingsData): Unit {
        if (data.size < 8) { return }
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let _ = d.readInt32()
            let _ = d.readString()
            return
        }
        if (constructor == 0x99622c0c) {
            let flags = d.readInt32()
            if ((flags & 1) != 0) {
                let boolVal = d.readUInt32()
                out.showPreviews = (boolVal == 0x997275b5)
            }
            if ((flags & 2) != 0) {
                let boolVal = d.readUInt32()
                out.silent = (boolVal == 0x997275b5)
            }
            if ((flags & 4) != 0) {
                out.muteUntil = d.readInt32()
                out.isMuted = out.muteUntil > 0
            }
        }
    }
}
