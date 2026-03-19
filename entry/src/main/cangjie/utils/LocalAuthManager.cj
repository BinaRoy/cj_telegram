package ohos_app_cangjie_entry.utils

import kit.PerformanceAnalysisKit.Hilog

/**
 * LocalAuthManager — 本地生物认证工具（非 TL/MTProto 服务）
 *
 * 对应 iOS LocalAuth.swift，使用 HarmonyOS @ohos.userIAM.userAuth 能力。
 * 当 Cangjie 绑定 userIAM kit 可用时，替换 stub 为真实 API 调用：
 *   - UserAuth.getAvailableStatus(authType, authTrustLevel) 检查设备支持
 *   - UserAuth.authenticate(challenge, authType, authTrustLevel, callback) 触发认证
 *
 * 与 AuthStorage 的 biometric 开关配合：仅当 getBiometricEnabled() 为 true 时，
 * 锁屏才显示生物认证按钮。
 */
public class LocalAuthManager {

    /**
     * 检查设备是否支持指纹/人脸生物认证
     */
    public func isBiometricAvailable(): Bool {
        // Stub: HarmonyOS userIAM.userAuth API 在 Cangjie 中暂未绑定。
        // 真实实现应调用 UserAuth.getAvailableStatus(AuthType.FACE, AuthTrustLevel.ATL1)
        // 或 AuthType.FINGERPRINT，返回 0 表示可用。
        Hilog.info(0, "CjTelegram", "[LocalAuthManager] isBiometricAvailable: stub returns false (userIAM not bound)")
        return false
    }

    /**
     * 获取设备支持的生物认证类型
     * @return "fingerprint" | "face" | "none"
     */
    public func getBiometricType(): String {
        if (!this.isBiometricAvailable()) {
            return "none"
        }
        // Stub: 真实实现应通过 getAvailableStatus 分别检查 FACE 和 FINGERPRINT
        return "none"
    }

    /**
     * 触发生物认证
     * @param reason 显示给用户的提示文案
     * @param callback (success: Bool, errorMessage: String) -> Unit
     */
    public func authenticateWithBiometric(reason: String, callback: (Bool, String) -> Unit): Unit {
        if (!this.isBiometricAvailable()) {
            callback(false, "Biometric not available")
            return
        }
        // Stub: 真实实现应调用 UserAuth.authenticate(...)，在回调中 invoke callback(success, msg)
        Hilog.info(0, "CjTelegram", "[LocalAuthManager] authenticateWithBiometric: stub, reason=${reason}")
        callback(false, "Biometric API not bound")
    }
}

private var _localAuthManagerInstance: Option<LocalAuthManager> = None

public func getLocalAuthManager(): LocalAuthManager {
    match (_localAuthManagerInstance) {
        case Some(mgr) => return mgr
        case None =>
            let mgr = LocalAuthManager()
            _localAuthManagerInstance = Some(mgr)
            return mgr
    }
}
