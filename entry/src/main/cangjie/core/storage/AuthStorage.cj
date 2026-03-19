package ohos_app_cangjie_entry.core.storage

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.{Base64, SHA256, ByteUtils}
import kit.ArkData.*
import kit.AbilityKit.UIAbilityContext
import std.time.DateTime

/**
 * 存储的用户数据
 */
public class StoredUserData {
    public var id: Int64 = 0
    public var firstName: String = ""
    public var lastName: String = ""
    public var username: String = ""
    public var phone: String = ""
    public var isPremium: Bool = false
}

/**
 * 账户信息 DTO — 用于 AccountManager 对外暴露当前账户
 * 对应 iOS Account 的 user 信息
 */
public class AccountInfo {
    public var userId: Int64 = 0
    public var firstName: String = ""
    public var lastName: String = ""
    public var phone: String = ""
    public var username: String = ""
}

/**
 * 存储的会话数据
 */
public class StoredSessionData {
    public var dcId: Int64 = 0
    public var authKey: String = ""       // Base64 encoded
    public var authKeyId: String = ""     // Base64 encoded
    public var serverSalt: String = ""    // Base64 encoded
    public var authKeyState: Int32 = 0
}

/**
 * 完整的认证数据
 */
public class StoredAuthData {
    public var user: Option<StoredUserData> = None
    public var session: Option<StoredSessionData> = None
    public var authState: Int32 = 0
    public var timestamp: Int64 = 0
}

/**
 * 认证存储管理器
 * 
 * 对应 TelegramHarmony 的 AuthStorage.ets
 * 
 * 使用 HarmonyOS Preferences API (用户首选项) 进行持久化存储
 * 数据在 App 重启后仍然保留（除非卸载/清除数据）
 * 
 * PreferencesValueType 枚举成员（注意大小写）：
 *   - PreferencesValueType.Integer(Int64) 存储整数
 *   - PreferencesValueType.StringData(String) 存储字符串
 *   - PreferencesValueType.BoolData(Bool)     存储布尔值
 *   - PreferencesValueType.Float64Data(Float64) 存储浮点数
 */

// Preferences 存储 key 常量
let KEY_AUTH_STATE = "auth_state"
let KEY_USER_ID = "user_id"
let KEY_USER_FIRST_NAME = "user_firstName"
let KEY_USER_LAST_NAME = "user_lastName"
let KEY_USER_USERNAME = "user_username"
let KEY_USER_PHONE = "user_phone"
let KEY_USER_IS_PREMIUM = "user_isPremium"
let KEY_SESSION_DC_ID = "session_dcId"
let KEY_SESSION_AUTH_KEY = "session_authKey"
let KEY_SESSION_AUTH_KEY_ID = "session_authKeyId"
let KEY_SESSION_SERVER_SALT = "session_serverSalt"
let KEY_SESSION_AUTH_KEY_STATE = "session_authKeyState"

// Phase R1: 同步状态点
let KEY_SYNC_PTS = "sync_pts"
let KEY_SYNC_QTS = "sync_qts"
let KEY_SYNC_DATE = "sync_date"
let KEY_SYNC_SEQ = "sync_seq"

// Phase T4.4: 外观设置
let KEY_APPEARANCE_THEME = "appearance_theme"
let KEY_APPEARANCE_TEXT_SIZE = "appearance_text_size"

// Phase T4.4 extended: 动画设置
let KEY_APPEARANCE_ANIMATION = "appearance_animation"

// Phase P4-10: 语言设置
let KEY_LANG_CODE = "lang_code"

// Phase P4-9: 下载设置
let KEY_DL_PHOTOS = "download_photos"
let KEY_DL_VIDEOS = "download_videos"
let KEY_DL_FILES = "download_files"
let KEY_DL_SAVE_GALLERY = "download_save_gallery"
let KEY_DL_DATA_SAVING = "download_data_saving"

// Chat background
let KEY_CHAT_BG_PATH = "chat_bg_path"

// Settings: Archive (keep archived unmuted)
let KEY_ARCHIVE_KEEP_UNMUTED = "archive_keep_unmuted"

// Settings: Power Saving
let KEY_POWER_SAVING = "power_saving"

// Phase P4-7: 密码锁
let KEY_PASSCODE_HASH = "passcode_hash"
let KEY_AUTO_LOCK_MINUTES = "auto_lock_minutes"
let KEY_PASSCODE_FAILED_ATTEMPTS = "passcode_failed_attempts"
let KEY_PASSCODE_LOCKOUT_UNTIL = "passcode_lockout_until"
let KEY_PASSCODE_BIOMETRIC_ENABLED = "passcode_biometric_enabled"

let PASSCODE_MAX_ATTEMPTS: Int32 = 5
let PASSCODE_LOCKOUT_SECONDS: Int64 = 60

private var _authStorageInstance: Option<AuthStorage> = None

public func getAuthStorage(): AuthStorage {
    match (_authStorageInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = AuthStorage()
            _authStorageInstance = Some(inst)
            return inst
    }
}

public class AuthStorage {
    private var preferences: Option<Preferences> = None
    private var initialized: Bool = false

    /**
     * 使用 UIAbilityContext 初始化 Preferences 持久化存储
     * 必须在 MainAbility.onWindowStageCreate 中调用
     * 
     * API: Preferences.getPreferences(StageContext, String)
     */
    public func initialize(context: UIAbilityContext): Unit {
        try {
            let prefs = Preferences.getPreferences(context, "telegram_auth")
            this.preferences = Some(prefs)
            this.initialized = true
            Hilog.info(0, "CjTelegram", "[AuthStorage] Initialized with Preferences (persistent storage)")
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to initialize Preferences: ${e}, falling back to memory")
            this.initialized = true
        }
    }

    public func isInitialized(): Bool {
        return this.initialized
    }

    // ==================== Auth State ====================

    public func saveAuthState(state: Int32): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.put(KEY_AUTH_STATE, PreferencesValueType.Integer(Int64(state)))
                    prefs.flush()
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Auth state saved (persistent): ${state}")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to save auth state: ${e}")
                }
            case None =>
                Hilog.info(0, "CjTelegram", "[AuthStorage] Preferences not initialized, cannot save auth state")
        }
    }

    public func getAuthState(): Int32 {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let val = prefs.get(KEY_AUTH_STATE, PreferencesValueType.Integer(0))
                    match (val) {
                        case PreferencesValueType.Integer(n) => return Int32(n)
                        case _ => return 0
                    }
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to get auth state: ${e}")
                    return 0
                }
            case None => return 0
        }
    }

    // ==================== User Data ====================

    public func saveUserData(user: StoredUserData): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.put(KEY_USER_ID, PreferencesValueType.Integer(user.id))
                    prefs.put(KEY_USER_FIRST_NAME, PreferencesValueType.StringData(user.firstName))
                    prefs.put(KEY_USER_LAST_NAME, PreferencesValueType.StringData(user.lastName))
                    prefs.put(KEY_USER_USERNAME, PreferencesValueType.StringData(user.username))
                    prefs.put(KEY_USER_PHONE, PreferencesValueType.StringData(user.phone))
                    prefs.put(KEY_USER_IS_PREMIUM, PreferencesValueType.BoolData(user.isPremium))
                    prefs.flush()
                    Hilog.info(0, "CjTelegram", "[AuthStorage] User data saved (persistent): ${user.firstName}")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to save user data: ${e}")
                }
            case None =>
                Hilog.info(0, "CjTelegram", "[AuthStorage] Preferences not initialized, cannot save user data")
        }
    }

    public func getUserData(): Option<StoredUserData> {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    if (!prefs.has(KEY_USER_ID)) {
                        return None
                    }
                    let user = StoredUserData()

                    let idVal = prefs.get(KEY_USER_ID, PreferencesValueType.Integer(0))
                    match (idVal) {
                        case PreferencesValueType.Integer(n) => user.id = n
                        case _ => ()
                    }

                    let fnVal = prefs.get(KEY_USER_FIRST_NAME, PreferencesValueType.StringData(""))
                    match (fnVal) {
                        case PreferencesValueType.StringData(s) => user.firstName = s
                        case _ => ()
                    }

                    let lnVal = prefs.get(KEY_USER_LAST_NAME, PreferencesValueType.StringData(""))
                    match (lnVal) {
                        case PreferencesValueType.StringData(s) => user.lastName = s
                        case _ => ()
                    }

                    let unVal = prefs.get(KEY_USER_USERNAME, PreferencesValueType.StringData(""))
                    match (unVal) {
                        case PreferencesValueType.StringData(s) => user.username = s
                        case _ => ()
                    }

                    let phVal = prefs.get(KEY_USER_PHONE, PreferencesValueType.StringData(""))
                    match (phVal) {
                        case PreferencesValueType.StringData(s) => user.phone = s
                        case _ => ()
                    }

                    let premVal = prefs.get(KEY_USER_IS_PREMIUM, PreferencesValueType.BoolData(false))
                    match (premVal) {
                        case PreferencesValueType.BoolData(b) => user.isPremium = b
                        case _ => ()
                    }

                    return Some(user)
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to get user data: ${e}")
                    return None
                }
            case None => return None
        }
    }

    // ==================== Session Data ====================

    public func saveSessionData(session: StoredSessionData): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.put(KEY_SESSION_DC_ID, PreferencesValueType.Integer(session.dcId))
                    prefs.put(KEY_SESSION_AUTH_KEY, PreferencesValueType.StringData(session.authKey))
                    prefs.put(KEY_SESSION_AUTH_KEY_ID, PreferencesValueType.StringData(session.authKeyId))
                    prefs.put(KEY_SESSION_SERVER_SALT, PreferencesValueType.StringData(session.serverSalt))
                    prefs.put(KEY_SESSION_AUTH_KEY_STATE, PreferencesValueType.Integer(Int64(session.authKeyState)))
                    prefs.flush()
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Session data saved (persistent) for DC${session.dcId}")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to save session data: ${e}")
                }
            case None =>
                Hilog.info(0, "CjTelegram", "[AuthStorage] Preferences not initialized, cannot save session data")
        }
    }

    public func getSessionData(): Option<StoredSessionData> {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    if (!prefs.has(KEY_SESSION_AUTH_KEY)) {
                        return None
                    }
                    let session = StoredSessionData()

                    let dcVal = prefs.get(KEY_SESSION_DC_ID, PreferencesValueType.Integer(0))
                    match (dcVal) {
                        case PreferencesValueType.Integer(n) => session.dcId = n
                        case _ => ()
                    }

                    let akVal = prefs.get(KEY_SESSION_AUTH_KEY, PreferencesValueType.StringData(""))
                    match (akVal) {
                        case PreferencesValueType.StringData(s) => session.authKey = s
                        case _ => ()
                    }

                    let akIdVal = prefs.get(KEY_SESSION_AUTH_KEY_ID, PreferencesValueType.StringData(""))
                    match (akIdVal) {
                        case PreferencesValueType.StringData(s) => session.authKeyId = s
                        case _ => ()
                    }

                    let ssVal = prefs.get(KEY_SESSION_SERVER_SALT, PreferencesValueType.StringData(""))
                    match (ssVal) {
                        case PreferencesValueType.StringData(s) => session.serverSalt = s
                        case _ => ()
                    }

                    let aksVal = prefs.get(KEY_SESSION_AUTH_KEY_STATE, PreferencesValueType.Integer(0))
                    match (aksVal) {
                        case PreferencesValueType.Integer(n) => session.authKeyState = Int32(n)
                        case _ => ()
                    }

                    return Some(session)
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to get session data: ${e}")
                    return None
                }
            case None => return None
        }
    }

    // ==================== Full Auth Data ====================

    public func saveFullAuthData(data: StoredAuthData): Unit {
        match (data.user) {
            case Some(user) => this.saveUserData(user)
            case None => ()
        }
        match (data.session) {
            case Some(session) => this.saveSessionData(session)
            case None => ()
        }
        this.saveAuthState(data.authState)
        Hilog.info(0, "CjTelegram", "[AuthStorage] Full auth data saved (persistent)")
    }

    public func getFullAuthData(): Option<StoredAuthData> {
        let authState = this.getAuthState()
        if (authState == 0) {
            return None
        }
        let data = StoredAuthData()
        data.authState = authState
        data.user = this.getUserData()
        data.session = this.getSessionData()
        return Some(data)
    }

    // ==================== Phase R1: Sync State ====================

    /**
     * 保存更新同步状态 (pts, qts, date, seq)
     * 作为增量更新 (getDifference) 的基准点
     */
    public func saveSyncState(pts: Int32, qts: Int32, date: Int32, seq: Int32): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.put(KEY_SYNC_PTS, PreferencesValueType.Integer(Int64(pts)))
                    prefs.put(KEY_SYNC_QTS, PreferencesValueType.Integer(Int64(qts)))
                    prefs.put(KEY_SYNC_DATE, PreferencesValueType.Integer(Int64(date)))
                    prefs.put(KEY_SYNC_SEQ, PreferencesValueType.Integer(Int64(seq)))
                    prefs.flush()
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Sync state saved: pts=${pts}, qts=${qts}, date=${date}, seq=${seq}")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to save sync state: ${e}")
                }
            case None =>
                Hilog.info(0, "CjTelegram", "[AuthStorage] Preferences not initialized, cannot save sync state")
        }
    }

    /**
     * 读取同步状态
     * 返回 (pts, qts, date, seq) 四元组，全为 0 表示无存储状态
     */
    public func getSyncState(): (Int32, Int32, Int32, Int32) {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    var pts: Int32 = 0
                    var qts: Int32 = 0
                    var date: Int32 = 0
                    var seq: Int32 = 0
                    
                    let ptsVal = prefs.get(KEY_SYNC_PTS, PreferencesValueType.Integer(0))
                    match (ptsVal) {
                        case PreferencesValueType.Integer(n) => pts = Int32(n)
                        case _ => ()
                    }
                    let qtsVal = prefs.get(KEY_SYNC_QTS, PreferencesValueType.Integer(0))
                    match (qtsVal) {
                        case PreferencesValueType.Integer(n) => qts = Int32(n)
                        case _ => ()
                    }
                    let dateVal = prefs.get(KEY_SYNC_DATE, PreferencesValueType.Integer(0))
                    match (dateVal) {
                        case PreferencesValueType.Integer(n) => date = Int32(n)
                        case _ => ()
                    }
                    let seqVal = prefs.get(KEY_SYNC_SEQ, PreferencesValueType.Integer(0))
                    match (seqVal) {
                        case PreferencesValueType.Integer(n) => seq = Int32(n)
                        case _ => ()
                    }
                    
                    return (pts, qts, date, seq)
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to get sync state: ${e}")
                    return (0, 0, 0, 0)
                }
            case None => return (0, 0, 0, 0)
        }
    }

    /**
     * 检查是否有保存的同步状态
     */
    public func hasSyncState(): Bool {
        let (pts, _, _, _) = this.getSyncState()
        return pts > 0
    }

    // ==================== Utility ====================

    public func hasStoredLogin(): Bool {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let authState = this.getAuthState()
                    // authState == 3 means Authorized
                    let hasUser = prefs.has(KEY_USER_ID)
                    let hasSession = prefs.has(KEY_SESSION_AUTH_KEY)
                    let result = authState == 3 && hasUser && hasSession
                    Hilog.info(0, "CjTelegram", "[AuthStorage] hasStoredLogin: ${result} (state=${authState}, user=${hasUser}, session=${hasSession})")
                    return result
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to check stored login: ${e}")
                    return false
                }
            case None =>
                Hilog.info(0, "CjTelegram", "[AuthStorage] Preferences not initialized")
                return false
        }
    }

    // ==================== Phase T4.4: Appearance Settings ====================
    
    public func saveAppearanceTheme(theme: Int32): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.put(KEY_APPEARANCE_THEME, PreferencesValueType.Integer(Int64(theme)))
                    prefs.flush()
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to save theme: ${e}")
                }
            case None => ()
        }
    }
    
    public func getAppearanceTheme(): Int32 {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let val = prefs.get(KEY_APPEARANCE_THEME, PreferencesValueType.Integer(0))
                    match (val) {
                        case PreferencesValueType.Integer(n) => return Int32(n)
                        case _ => return 0
                    }
                } catch (e: Exception) {
                    return 0
                }
            case None => return 0
        }
    }
    
    public func saveAppearanceTextSize(size: Int32): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.put(KEY_APPEARANCE_TEXT_SIZE, PreferencesValueType.Integer(Int64(size)))
                    prefs.flush()
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to save text size: ${e}")
                }
            case None => ()
        }
    }
    
    public func getAppearanceTextSize(): Int32 {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let val = prefs.get(KEY_APPEARANCE_TEXT_SIZE, PreferencesValueType.Integer(16))
                    match (val) {
                        case PreferencesValueType.Integer(n) => return Int32(n)
                        case _ => return 16
                    }
                } catch (e: Exception) {
                    return 16
                }
            case None => return 16
        }
    }

    public func saveAnimationEnabled(enabled: Bool): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let v: Int64 = if (enabled) { 1 } else { 0 }
                    prefs.put(KEY_APPEARANCE_ANIMATION, PreferencesValueType.Integer(v))
                    prefs.flush()
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Saved animationEnabled: ${enabled}")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to save animation: ${e}")
                }
            case None => ()
        }
    }

    public func getAnimationEnabled(): Bool {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let val = prefs.get(KEY_APPEARANCE_ANIMATION, PreferencesValueType.Integer(1))
                    match (val) {
                        case PreferencesValueType.Integer(n) => return n != 0
                        case _ => return true
                    }
                } catch (e: Exception) {
                    return true
                }
            case None => return true
        }
    }

    // ==================== Chat Background ====================

    public func saveChatBackground(path: String): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.put(KEY_CHAT_BG_PATH, PreferencesValueType.StringData(path))
                    prefs.flush()
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Chat background saved: ${path}")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to save chat background: ${e}")
                }
            case None => ()
        }
    }

    public func getChatBackground(): String {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let val = prefs.get(KEY_CHAT_BG_PATH, PreferencesValueType.StringData(""))
                    match (val) {
                        case PreferencesValueType.StringData(s) => return s
                        case _ => return ""
                    }
                } catch (e: Exception) {
                    return ""
                }
            case None => return ""
        }
    }

    // ==================== Settings: Archive ====================

    public func saveArchiveKeepUnmuted(enabled: Bool): Unit {
        this.saveBoolPref(KEY_ARCHIVE_KEEP_UNMUTED, enabled)
    }
    public func getArchiveKeepUnmuted(): Bool {
        return this.getBoolPref(KEY_ARCHIVE_KEEP_UNMUTED, false)
    }

    // ==================== Settings: Power Saving ====================

    public func savePowerSaving(enabled: Bool): Unit {
        this.saveBoolPref(KEY_POWER_SAVING, enabled)
    }
    public func getPowerSaving(): Bool {
        return this.getBoolPref(KEY_POWER_SAVING, false)
    }

    // ==================== Phase P4-10: Language Settings ====================

    public func saveLangCode(code: String): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.put(KEY_LANG_CODE, PreferencesValueType.StringData(code))
                    prefs.flush()
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Saved langCode: ${code}")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to save langCode: ${e}")
                }
            case None => ()
        }
    }

    public func getLangCode(): String {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let val = prefs.get(KEY_LANG_CODE, PreferencesValueType.StringData("en"))
                    match (val) {
                        case PreferencesValueType.StringData(s) => return s
                        case _ => return "en"
                    }
                } catch (e: Exception) {
                    return "en"
                }
            case None => return "en"
        }
    }

    // ==================== Phase P4-9: Download Settings ====================

    private func saveBoolPref(key: String, value: Bool): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let v: Int64 = if (value) { 1 } else { 0 }
                    prefs.put(key, PreferencesValueType.Integer(v))
                    prefs.flush()
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to save ${key}: ${e}")
                }
            case None => ()
        }
    }

    private func getBoolPref(key: String, defaultVal: Bool): Bool {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let dv: Int64 = if (defaultVal) { 1 } else { 0 }
                    let val = prefs.get(key, PreferencesValueType.Integer(dv))
                    match (val) {
                        case PreferencesValueType.Integer(n) => return n != 0
                        case _ => return defaultVal
                    }
                } catch (e: Exception) {
                    return defaultVal
                }
            case None => return defaultVal
        }
    }

    public func saveDownloadPhotos(enabled: Bool): Unit {
        this.saveBoolPref(KEY_DL_PHOTOS, enabled)
    }
    public func getDownloadPhotos(): Bool {
        return this.getBoolPref(KEY_DL_PHOTOS, true)
    }

    public func saveDownloadVideos(enabled: Bool): Unit {
        this.saveBoolPref(KEY_DL_VIDEOS, enabled)
    }
    public func getDownloadVideos(): Bool {
        return this.getBoolPref(KEY_DL_VIDEOS, false)
    }

    public func saveDownloadFiles(enabled: Bool): Unit {
        this.saveBoolPref(KEY_DL_FILES, enabled)
    }
    public func getDownloadFiles(): Bool {
        return this.getBoolPref(KEY_DL_FILES, false)
    }

    public func saveSaveToGallery(enabled: Bool): Unit {
        this.saveBoolPref(KEY_DL_SAVE_GALLERY, enabled)
    }
    public func getSaveToGallery(): Bool {
        return this.getBoolPref(KEY_DL_SAVE_GALLERY, false)
    }

    public func saveDataSaving(enabled: Bool): Unit {
        this.saveBoolPref(KEY_DL_DATA_SAVING, enabled)
    }
    public func getDataSaving(): Bool {
        return this.getBoolPref(KEY_DL_DATA_SAVING, false)
    }

    // ==================== Phase P4-7: Passcode Lock ====================

    public func savePasscodeHash(hash: String): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.put(KEY_PASSCODE_HASH, PreferencesValueType.StringData(hash))
                    prefs.flush()
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Passcode hash saved")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to save passcode: ${e}")
                }
            case None => ()
        }
    }

    /**
     * 从明文密码保存：计算 hash 后调用 savePasscodeHash
     */
    public func savePasscodeFromPlain(plainPasscode: String): Unit {
        let hash = this.hashPasscode(plainPasscode)
        this.savePasscodeHash(hash)
    }

    public func getPasscodeHash(): String {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let val = prefs.get(KEY_PASSCODE_HASH, PreferencesValueType.StringData(""))
                    match (val) {
                        case PreferencesValueType.StringData(s) => return s
                        case _ => return ""
                    }
                } catch (e: Exception) {
                    return ""
                }
            case None => return ""
        }
    }

    public func hasPasscode(): Bool {
        return this.getPasscodeHash().size > 0
    }

    public func saveAutoLockMinutes(minutes: Int32): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.put(KEY_AUTO_LOCK_MINUTES, PreferencesValueType.Integer(Int64(minutes)))
                    prefs.flush()
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to save auto-lock: ${e}")
                }
            case None => ()
        }
    }

    public func getAutoLockMinutes(): Int32 {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let val = prefs.get(KEY_AUTO_LOCK_MINUTES, PreferencesValueType.Integer(5))
                    match (val) {
                        case PreferencesValueType.Integer(n) => return Int32(n)
                        case _ => return 5
                    }
                } catch (e: Exception) {
                    return 5
                }
            case None => return 5
        }
    }

    public func clearPasscode(): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.delete(KEY_PASSCODE_HASH)
                    prefs.delete(KEY_AUTO_LOCK_MINUTES)
                    prefs.delete(KEY_PASSCODE_FAILED_ATTEMPTS)
                    prefs.delete(KEY_PASSCODE_LOCKOUT_UNTIL)
                    prefs.delete(KEY_PASSCODE_BIOMETRIC_ENABLED)
                    prefs.flush()
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Passcode cleared")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to clear passcode: ${e}")
                }
            case None => ()
        }
    }

    /**
     * 验证密码：计算 hash 与存储比对，成功时重置失败次数
     */
    public func verifyPasscode(code: String): Bool {
        let hash = this.hashPasscode(code)
        let stored = this.getPasscodeHash()
        if (hash == stored) {
            this.resetFailedAttempts()
            return true
        }
        return false
    }

    private func hashPasscode(code: String): String {
        let bytes = this.passcodeToBytes(code)
        let hash = SHA256.hash(bytes)
        return ByteUtils.toHex(hash)
    }

    private func passcodeToBytes(code: String): Array<Byte> {
        let runes = code.toRuneArray()
        let result = Array<Byte>(runes.size, repeat: 0)
        var i: Int64 = 0
        while (i < runes.size) {
            result[i] = UInt8(UInt32(runes[i]) & 0xFF)
            i = i + 1
        }
        return result
    }

    /**
     * 记录一次失败尝试，超过 N 次后进入锁定
     */
    public func recordFailedAttempt(): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    var count = this.getFailedAttempts()
                    count = count + 1
                    prefs.put(KEY_PASSCODE_FAILED_ATTEMPTS, PreferencesValueType.Integer(Int64(count)))
                    if (count >= PASSCODE_MAX_ATTEMPTS) {
                        let now = DateTime.now().toUnixTimeStamp().toSeconds()
                        let lockoutUntil = now + PASSCODE_LOCKOUT_SECONDS
                        prefs.put(KEY_PASSCODE_LOCKOUT_UNTIL, PreferencesValueType.Integer(lockoutUntil))
                        Hilog.info(0, "CjTelegram", "[AuthStorage] Passcode lockout until ${lockoutUntil}")
                    }
                    prefs.flush()
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to record failed attempt: ${e}")
                }
            case None => ()
        }
    }

    public func getFailedAttempts(): Int32 {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let val = prefs.get(KEY_PASSCODE_FAILED_ATTEMPTS, PreferencesValueType.Integer(0))
                    match (val) {
                        case PreferencesValueType.Integer(n) => return Int32(n)
                        case _ => return 0
                    }
                } catch (e: Exception) {
                    return 0
                }
            case None => return 0
        }
    }

    public func resetFailedAttempts(): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.delete(KEY_PASSCODE_FAILED_ATTEMPTS)
                    prefs.delete(KEY_PASSCODE_LOCKOUT_UNTIL)
                    prefs.flush()
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to reset failed attempts: ${e}")
                }
            case None => ()
        }
    }

    public func isLockedOut(): Bool {
        return this.getLockoutRemainingSeconds() > 0
    }

    public func getLockoutRemainingSeconds(): Int32 {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    let val = prefs.get(KEY_PASSCODE_LOCKOUT_UNTIL, PreferencesValueType.Integer(0))
                    match (val) {
                        case PreferencesValueType.Integer(until) =>
                            let now = DateTime.now().toUnixTimeStamp().toSeconds()
                            let remaining = until - now
                            return if (remaining > 0) { Int32(remaining) } else { 0 }
                        case _ => return 0
                    }
                } catch (e: Exception) {
                    return 0
                }
            case None => return 0
        }
    }

    public func saveBiometricEnabled(enabled: Bool): Unit {
        this.saveBoolPref(KEY_PASSCODE_BIOMETRIC_ENABLED, enabled)
    }

    public func getBiometricEnabled(): Bool {
        return this.getBoolPref(KEY_PASSCODE_BIOMETRIC_ENABLED, false)
    }

    public func clearAll(): Unit {
        match (this.preferences) {
            case Some(prefs) =>
                try {
                    prefs.delete(KEY_AUTH_STATE)
                    prefs.delete(KEY_USER_ID)
                    prefs.delete(KEY_USER_FIRST_NAME)
                    prefs.delete(KEY_USER_LAST_NAME)
                    prefs.delete(KEY_USER_USERNAME)
                    prefs.delete(KEY_USER_PHONE)
                    prefs.delete(KEY_USER_IS_PREMIUM)
                    prefs.delete(KEY_SESSION_DC_ID)
                    prefs.delete(KEY_SESSION_AUTH_KEY)
                    prefs.delete(KEY_SESSION_AUTH_KEY_ID)
                    prefs.delete(KEY_SESSION_SERVER_SALT)
                    prefs.delete(KEY_SESSION_AUTH_KEY_STATE)
                    // Phase R1: 清除同步状态
                    prefs.delete(KEY_SYNC_PTS)
                    prefs.delete(KEY_SYNC_QTS)
                    prefs.delete(KEY_SYNC_DATE)
                    prefs.delete(KEY_SYNC_SEQ)
                    // Phase P4-7: 清除密码锁
                    prefs.delete(KEY_PASSCODE_HASH)
                    prefs.delete(KEY_AUTO_LOCK_MINUTES)
                    prefs.delete(KEY_PASSCODE_FAILED_ATTEMPTS)
                    prefs.delete(KEY_PASSCODE_LOCKOUT_UNTIL)
                    prefs.delete(KEY_PASSCODE_BIOMETRIC_ENABLED)
                    prefs.flush()
                    Hilog.info(0, "CjTelegram", "[AuthStorage] All auth data cleared (persistent)")
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[AuthStorage] Failed to clear auth data: ${e}")
                }
            case None =>
                Hilog.info(0, "CjTelegram", "[AuthStorage] Preferences not initialized, cannot clear")
        }
    }
}
