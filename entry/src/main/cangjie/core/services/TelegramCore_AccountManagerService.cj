package ohos_app_cangjie_entry.core.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.resetGlobalClient
import ohos_app_cangjie_entry.core.storage.{getAuthStorage, StoredUserData, StoredSessionData, AccountInfo}
import ohos_app_cangjie_entry.services.getRealAuthService
/**
 * TelegramCore 账户管理器服务 — 账户生命周期与数据访问
 *
 * 对应 Telegram-iOS TelegramCore/Account/AccountManager + AccountIntermediateState
 * 管理账户状态查询、用户/会话数据访问、登出清理流程
 *
 * 账户中间状态机：unauthorized(0) → awaitingCode(1) → awaitingPassword(2) → authorized(3)
 * AuthStorage 持久化 authState；登录流程中仅 0 和 3 被持久化
 *
 * 核心决策：
 * - 委托 AuthStorage 读写数据，不创建独立存储
 * - 委托 RealAuthService.logout 执行 auth.logOut TL + 存储清理
 * - 委托 core.mtproto.resetGlobalClient 断开网络，不直接操作 MTProtoClient
 */
// 账户中间状态常量（与 AuthStorage.authState 对齐）
public let ACCOUNT_STATE_UNAUTHORIZED: Int32 = 0
public let ACCOUNT_STATE_AWAITING_CODE: Int32 = 1
public let ACCOUNT_STATE_AWAITING_PASSWORD: Int32 = 2
public let ACCOUNT_STATE_AUTHORIZED: Int32 = 3
private var _accountManagerServiceInstance: Option<TelegramCore_AccountManagerService> = None

public func getTelegramCore_AccountManagerService(): TelegramCore_AccountManagerService {
    match (_accountManagerServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = TelegramCore_AccountManagerService()
            _accountManagerServiceInstance = Some(inst)
            return inst
    }
}

public class TelegramCore_AccountManagerService {
    public init() {}

    /**
     * 是否已登录
     * 委托 AuthStorage.hasStoredLogin
     */
    public func isLoggedIn(): Bool {
        let storage = getAuthStorage()
        return storage.hasStoredLogin()
    }

    /**
     * 获取当前 DC ID
     * 委托 AuthStorage.getSessionData
     */
    public func getCurrentDcId(): Int64 {
        let storage = getAuthStorage()
        match (storage.getSessionData()) {
            case Some(session) => return session.dcId
            case None => return -1
        }
    }

    /**
     * 获取当前用户数据
     * 委托 AuthStorage.getUserData
     */
    public func getCurrentUserData(): Option<StoredUserData> {
        let storage = getAuthStorage()
        return storage.getUserData()
    }

    /**
     * 获取当前会话数据
     * 委托 AuthStorage.getSessionData
     */
    public func getSessionData(): Option<StoredSessionData> {
        let storage = getAuthStorage()
        return storage.getSessionData()
    }

    /**
     * 获取账户中间状态
     * 委托 AuthStorage.getAuthState
     * 0=unauthorized, 1=awaitingCode, 2=awaitingPassword, 3=authorized
     */
    public func getAccountIntermediateState(): Int32 {
        let storage = getAuthStorage()
        return storage.getAuthState()
    }

    /**
     * 获取当前账户信息（userId, firstName, lastName, phone, username）
     * 委托 AuthStorage.getUserData，映射为 AccountInfo
     */
    public func getCurrentAccountInfo(): Option<AccountInfo> {
        match (this.getCurrentUserData()) {
            case Some(user) =>
                let info = AccountInfo()
                info.userId = user.id
                info.firstName = user.firstName
                info.lastName = user.lastName
                info.phone = user.phone
                info.username = user.username
                return Some(info)
            case None => return None
        }
    }

    /**
     * 切换到指定账户
     * 单账户模式下：仅当 userId 与当前用户一致时返回 true（无操作）
     * 多账户扩展时：可切换活跃账户
     */
    public func switchToAccount(userId: Int64): Bool {
        match (this.getCurrentUserData()) {
            case Some(user) =>
                if (user.id == userId) {
                    Hilog.info(0, "CjTelegram", "[AccountManagerService] switchToAccount: already active userId=${userId}")
                    return true
                }
                Hilog.info(0, "CjTelegram", "[AccountManagerService] switchToAccount: multi-account not supported, current=${user.id}")
                return false
            case None =>
                Hilog.info(0, "CjTelegram", "[AccountManagerService] switchToAccount: not logged in")
                return false
        }
    }

    /**
     * 登出：执行完整清理流程
     * 1. 委托 RealAuthService.logout（auth.logOut TL + 存储清理 + SessionManager 清理）
     * 2. 委托 resetGlobalClient 断开网络
     */
    public func logout(): Unit {
        Hilog.info(0, "CjTelegram", "[AccountManagerService] Logout: delegating to RealAuthService + resetGlobalClient")
        getRealAuthService().logout()
        resetGlobalClient()
    }
}
