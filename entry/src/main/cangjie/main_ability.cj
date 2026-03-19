package ohos_app_cangjie_entry

import kit.PerformanceAnalysisKit.Hilog
import kit.AbilityKit.Want
import kit.AbilityKit.UIAbility
import kit.AbilityKit.UIAbilityContext
import kit.AbilityKit.LaunchParam
import kit.AbilityKit.LaunchReason
import kit.ArkUI.WindowStage
import kit.LocalizationKit.*
import kit.CoreFileKit.*
import ohos_app_cangjie_entry.core.storage.getAuthStorage
import ohos_app_cangjie_entry.core.storage.setDefaultChatBgPath
import ohos_app_cangjie_entry.core.mtproto.{SessionManager, SessionData, SessionInfo, getMainClientDcId}
import ohos_app_cangjie_entry.core.storage.StoredSessionData
import ohos_app_cangjie_entry.services.{setAppFilesDir, setGlobalAbilityContext, getUserPhotoService}

/**
 * 全局 UIAbilityContext，供 AuthStorage 等需要持久化的模块使用
 */
public var globalAbilityContext: Option<UIAbilityContext> = None

class MainAbility <: UIAbility {
    public init() {
        super()
        registerSelf()
    }

    public override func onCreate(want: Want, launchParam: LaunchParam): Unit {
        Hilog.info(1, "Cangjie", "MainAbility OnCreated.${want.abilityName}")
        // 保存全局 Context（this.context 是 UIAbilityContext，隐式包装为 Option）
        globalAbilityContext = this.context
        match (launchParam.launchReason) {
            case LaunchReason.StartAbility => Hilog.info(1, "Cangjie", "START_ABILITY")
            case _ => ()
        }
    }

    public override func onWindowStageCreate(windowStage: WindowStage): Unit {
        Hilog.info(1, "Cangjie", "MainAbility onWindowStageCreate.")

        // 初始化持久化存储
        // this.context 是 UIAbilityContext（非 Option），直接使用
        Hilog.info(1, "Cangjie", "Initializing AuthStorage with Preferences...")
        let storage = getAuthStorage()
        storage.initialize(this.context)
        
        // 保存文件目录供照片下载等功能使用
        setAppFilesDir(this.context.filesDir)
        
        // 保存全局 Context 供 MediaLibrary 等功能使用
        setGlobalAbilityContext(this.context)

        // 清理旧版 file:// 头像缓存（已改用 data URL）
        getUserPhotoService().clearDiskCache()

        // 从 rawfile 提取默认聊天背景到文件系统（@rawfile() 宏在 @Component 中会导致启动崩溃）
        extractDefaultChatBg(this.context)

        // 设置 SessionManager 回调：从持久化存储加载/保存会话
        SessionManager.setLoadCallback({=>
            let sd = storage.getSessionData()
            match (sd) {
                case Some(stored) =>
                    let data = SessionData()
                    data.dcId = stored.dcId
                    if (!stored.authKey.isEmpty()) {
                        data.authKey = Some(stored.authKey)
                    }
                    if (!stored.authKeyId.isEmpty()) {
                        data.authKeyId = Some(stored.authKeyId)
                    }
                    if (!stored.serverSalt.isEmpty()) {
                        data.serverSalt = Some(stored.serverSalt)
                    }
                    data.authKeyState = stored.authKeyState
                    return Some(data)
                case None => return None
            }
        })

        SessionManager.setPersistCallback({ session =>
            let exported = SessionManager.exportSessionData(session)

            let mainDc = getMainClientDcId()
            if (mainDc > 0 && exported.dcId != mainDc) {
                return
            }

            let storedSession = StoredSessionData()
            storedSession.dcId = exported.dcId
            match (exported.authKey) {
                case Some(ak) => storedSession.authKey = ak
                case None => ()
            }
            match (exported.authKeyId) {
                case Some(akId) => storedSession.authKeyId = akId
                case None => ()
            }
            match (exported.serverSalt) {
                case Some(ss) => storedSession.serverSalt = ss
                case None => ()
            }
            storedSession.authKeyState = exported.authKeyState
            storage.saveSessionData(storedSession)
        })

        Hilog.info(1, "Cangjie", "AuthStorage + SessionManager callbacks initialized.")

        windowStage.loadContent("EntryView")
    }
}

/**
 * 从 rawfile 提取默认聊天背景到 filesDir
 *
 * @rawfile() 宏在 @Component build() 中会生成静态初始化代码调用 __GenerateResource__，
 * 该 native 符号在 CJ 运行时加载 .so 时无法解析，导致 SIGSEGV。
 * 改为在 UIAbility 中通过 ResourceManager API 运行时读取并写入文件系统。
 */
func extractDefaultChatBg(context: UIAbilityContext): Unit {
    let filesDir = context.filesDir
    let bgDir = filesDir + "/chat_bg"
    let defaultPath = bgDir + "/default.png"

    Hilog.info(0, "CjTelegram", "[MainAbility] extractDefaultChatBg: filesDir=${filesDir}, target=${defaultPath}")

    // Check if already extracted AND valid (non-empty)
    try {
        let exists = FileIo.access(defaultPath)
        if (exists) {
            let st = FileIo.stat(defaultPath)
            if (st.size > 1000) {
                setDefaultChatBgPath(defaultPath)
                Hilog.info(0, "CjTelegram", "[MainAbility] Default chat bg cached: ${defaultPath} (${st.size} bytes)")
                return
            }
            // File exists but is empty/corrupted — delete and re-extract
            Hilog.info(0, "CjTelegram", "[MainAbility] Stale bg file (${st.size} bytes), re-extracting")
            try { FileIo.unlink(defaultPath) } catch (_e2: Exception) {}
        }
    } catch (_e: Exception) {
        Hilog.info(0, "CjTelegram", "[MainAbility] access/stat check: file not found, will extract")
    }

    try { FileIo.mkdir(bgDir) } catch (_e: Exception) {}

    try {
        let rm = context.resourceManager
        Hilog.info(0, "CjTelegram", "[MainAbility] Reading rawfile chat_bg_default.png...")
        let data = rm.getRawFileContent("chat_bg_default.png")
        Hilog.info(0, "CjTelegram", "[MainAbility] Rawfile read: ${data.size} bytes")

        if (data.size > 0) {
            let file = FileIo.open(defaultPath, mode: 0o1101)
            let written = FileIo.write(file.fd, data)
            FileIo.close(file)
            Hilog.info(0, "CjTelegram", "[MainAbility] Wrote ${written} / ${data.size} bytes to ${defaultPath}")

            // Verify
            let verifyStat = FileIo.stat(defaultPath)
            Hilog.info(0, "CjTelegram", "[MainAbility] Verify: file size on disk = ${verifyStat.size}")

            if (verifyStat.size > 0) {
                setDefaultChatBgPath(defaultPath)
                Hilog.info(0, "CjTelegram", "[MainAbility] Default chat bg ready: ${defaultPath}")
            } else {
                Hilog.info(0, "CjTelegram", "[MainAbility] WARNING: file on disk is 0 bytes after write!")
            }
        } else {
            Hilog.info(0, "CjTelegram", "[MainAbility] Rawfile chat_bg_default.png returned 0 bytes")
        }
    } catch (e: Exception) {
        Hilog.info(0, "CjTelegram", "[MainAbility] Extract default chat bg FAILED: ${e}")
    }
}
