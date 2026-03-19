package ohos_app_cangjie_entry.adapters

import ohos_app_cangjie_entry.core.storage.{StoredUserData, StoredSessionData, AccountInfo}
import ohos_app_cangjie_entry.core.services.getTelegramCore_AccountManagerService
/**
 * TelegramCore 账户管理器适配层 — 对外接口
 *
 * 对应 Telegram-iOS TelegramCore/Account 对外 API
 * 为上层业务提供 isLoggedIn、logout、getCurrentUserData 等易用接口
 */
private var _adapterInstance: Option<TelegramCore_AccountManagerAdapter> = None

public func getTelegramCore_AccountManagerAdapter(): TelegramCore_AccountManagerAdapter {
    match (_adapterInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = TelegramCore_AccountManagerAdapter()
            _adapterInstance = Some(inst)
            return inst
    }
}

public class TelegramCore_AccountManagerAdapter {
    public init() {}

    /**
     * 是否已登录
     */
    public func isLoggedIn(): Bool {
        return getTelegramCore_AccountManagerService().isLoggedIn()
    }

    /**
     * 获取当前 DC ID
     */
    public func getCurrentDcId(): Int64 {
        return getTelegramCore_AccountManagerService().getCurrentDcId()
    }

    /**
     * 获取当前用户数据
     */
    public func getCurrentUserData(): Option<StoredUserData> {
        return getTelegramCore_AccountManagerService().getCurrentUserData()
    }

    /**
     * 获取当前会话数据
     */
    public func getSessionData(): Option<StoredSessionData> {
        return getTelegramCore_AccountManagerService().getSessionData()
    }

    /**
     * 获取账户中间状态
     * 0=unauthorized, 1=awaitingCode, 2=awaitingPassword, 3=authorized
     */
    public func getAccountIntermediateState(): Int32 {
        return getTelegramCore_AccountManagerService().getAccountIntermediateState()
    }

    /**
     * 获取当前账户信息（userId, firstName, lastName, phone, username）
     */
    public func getCurrentAccountInfo(): Option<AccountInfo> {
        return getTelegramCore_AccountManagerService().getCurrentAccountInfo()
    }

    /**
     * 切换到指定账户
     * 单账户模式下：仅当 userId 与当前用户一致时返回 true
     */
    public func switchToAccount(userId: Int64): Bool {
        return getTelegramCore_AccountManagerService().switchToAccount(userId)
    }

    /**
     * 登出（完整清理：RealAuthService + NetworkService.resetGlobalClient）
     */
    public func logout(): Unit {
        getTelegramCore_AccountManagerService().logout()
    }
}
