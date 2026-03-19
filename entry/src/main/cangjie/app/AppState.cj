package ohos_app_cangjie_entry.app

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.core.mtproto.*
import std.collection.HashMap

/**
 * 全局应用状态管理（Phase G1）
 * 
 * 参照 TelegramHarmony AppState.ets
 * 
 * 集中管理:
 * - 当前登录用户信息
 * - 应用生命周期状态
 * - 全局配置
 * - 服务实例缓存
 */

// ==================== 单例 ====================

private var _appStateInstance: Option<AppState> = None

public func getAppState(): AppState {
    match (_appStateInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = AppState()
            _appStateInstance = Some(inst)
            return inst
    }
}

// ==================== 应用状态枚举 ====================

public enum AppLifecycleState {
    | Foreground
    | Background
    | Inactive
}

public enum AuthStatus {
    | NotAuthenticated
    | Authenticating
    | Authenticated
    | Error
}

// ==================== AppState ====================

public class AppState {
    // 当前登录用户
    public var currentUserId: Int64 = 0
    public var currentUserName: String = ""
    public var currentUserPhone: String = ""
    public var currentUsername: String = ""
    
    // 认证状态
    public var authStatus: AuthStatus = AuthStatus.NotAuthenticated
    
    // 应用生命周期
    public var lifecycleState: AppLifecycleState = AppLifecycleState.Foreground
    
    // 全局配置
    public var notificationsEnabled: Bool = true
    public var darkModeEnabled: Bool = false
    public var textSizeMultiplier: Float64 = 1.0
    public var language: String = "zh-CN"
    
    // 网络状态
    public var isConnected: Bool = true
    public var isConnecting: Bool = false
    
    // 缓存统计
    public var cachedUsersCount: Int64 = 0
    public var cachedChatsCount: Int64 = 0
    
    /**
     * 初始化应用状态（从 AuthService 获取当前用户）
     */
    public func initialize() {
        let authService = getRealAuthService()
        match (authService.getCurrentUser()) {
            case Some(user) =>
                this.currentUserId = user.id
                this.currentUserName = user.firstName
                if (user.lastName.size > 0) {
                    this.currentUserName = "${user.firstName} ${user.lastName}"
                }
                this.currentUserPhone = user.phone
                this.currentUsername = user.username
                this.authStatus = AuthStatus.Authenticated
                Hilog.info(0, "CjTelegram", "[AppState] Initialized with user: ${this.currentUserName}")
            case None =>
                this.authStatus = AuthStatus.NotAuthenticated
                Hilog.info(0, "CjTelegram", "[AppState] No authenticated user")
        }
    }
    
    /**
     * 更新认证状态
     */
    public func setAuthenticated(userId: Int64, userName: String, phone: String, username: String) {
        this.currentUserId = userId
        this.currentUserName = userName
        this.currentUserPhone = phone
        this.currentUsername = username
        this.authStatus = AuthStatus.Authenticated
    }
    
    /**
     * 清除认证状态（登出）
     */
    public func clearAuthentication() {
        this.currentUserId = 0
        this.currentUserName = ""
        this.currentUserPhone = ""
        this.currentUsername = ""
        this.authStatus = AuthStatus.NotAuthenticated
    }
    
    /**
     * 更新网络状态
     */
    public func setNetworkState(connected: Bool, connecting: Bool) {
        this.isConnected = connected
        this.isConnecting = connecting
    }
    
    /**
     * 进入前台
     */
    public func onForeground() {
        this.lifecycleState = AppLifecycleState.Foreground
        Hilog.info(0, "CjTelegram", "[AppState] App entered foreground")
    }
    
    /**
     * 进入后台
     */
    public func onBackground() {
        this.lifecycleState = AppLifecycleState.Background
        Hilog.info(0, "CjTelegram", "[AppState] App entered background")
    }
}
