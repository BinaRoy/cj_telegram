package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.storage.getAuthStorage
import ohos_app_cangjie_entry.utils.getLocalAuthManager

/**
 * App Lock Service (app_lock)
 *
 * Settings-specific operations for passcode lock: enable, disable, change passcode,
 * set auto-lock timeout, toggle biometric. Wraps AuthStorage (local storage only, no TL).
 *
 * AppLockStateService: lock state (locked/unlocked, auto-lock timer).
 * AuthStorage: passcode hash, auto-lock minutes, biometric preference.
 *
 * iOS reference: AppLock module
 */
private var _appLockServiceInstance: Option<AppLockService> = None

public func getAppLockService(): AppLockService {
    match (_appLockServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = AppLockService()
            _appLockServiceInstance = Some(inst)
            return inst
    }
}

public class AppLockService {

    /**
     * Check if passcode is enabled.
     */
    public func hasPasscode(): Bool {
        return getAuthStorage().hasPasscode()
    }

    /**
     * Get auto-lock timeout in minutes (0 = disabled).
     */
    public func getAutoLockMinutes(): Int32 {
        return getAuthStorage().getAutoLockMinutes()
    }

    /**
     * Get biometric unlock preference.
     */
    public func getBiometricEnabled(): Bool {
        return getAuthStorage().getBiometricEnabled()
    }

    /**
     * Check if biometric (fingerprint/face) is available on device.
     */
    public func isBiometricAvailable(): Bool {
        return getLocalAuthManager().isBiometricAvailable()
    }

    /**
     * Check if lockout is active (too many failed attempts).
     */
    public func isLockedOut(): Bool {
        return getAuthStorage().isLockedOut()
    }

    /**
     * Get remaining lockout seconds.
     */
    public func getLockoutRemainingSeconds(): Int32 {
        return getAuthStorage().getLockoutRemainingSeconds()
    }

    /**
     * Enable passcode. Caller must ensure passcode and confirmPasscode match and length >= 4.
     * Returns true on success. Unlocks app after enable.
     */
    public func enablePasscode(passcode: String, confirmPasscode: String): Bool {
        if (passcode.size < 4) {
            return false
        }
        if (passcode != confirmPasscode) {
            return false
        }
        let storage = getAuthStorage()
        storage.savePasscodeFromPlain(passcode)
        getAppLockStateService().unlock()
        Hilog.info(0, "CjTelegram", "[AppLockService] Passcode enabled")
        return true
    }

    /**
     * Disable passcode. Verifies current passcode first.
     * Returns true on success.
     */
    public func disablePasscode(passcode: String): Bool {
        let storage = getAuthStorage()
        if (!storage.verifyPasscode(passcode)) {
            storage.recordFailedAttempt()
            return false
        }
        storage.clearPasscode()
        getAppLockStateService().unlock()
        Hilog.info(0, "CjTelegram", "[AppLockService] Passcode disabled")
        return true
    }

    /**
     * Change passcode. Verifies old passcode, then saves new.
     * Returns true on success.
     */
    public func changePasscode(oldPasscode: String, newPasscode: String, confirmNewPasscode: String): Bool {
        let storage = getAuthStorage()
        if (!storage.verifyPasscode(oldPasscode)) {
            storage.recordFailedAttempt()
            return false
        }
        if (newPasscode.size < 4) {
            return false
        }
        if (newPasscode != confirmNewPasscode) {
            return false
        }
        storage.savePasscodeFromPlain(newPasscode)
        Hilog.info(0, "CjTelegram", "[AppLockService] Passcode changed")
        return true
    }

    /**
     * Save auto-lock timeout in minutes.
     */
    public func saveAutoLockMinutes(minutes: Int32): Unit {
        getAuthStorage().saveAutoLockMinutes(minutes)
        let minStr = "${minutes}"
        Hilog.info(0, "CjTelegram", "[AppLockService] Auto-lock set to %{public}s minutes", [minStr])
    }

    /**
     * Set biometric unlock preference.
     */
    public func setBiometricEnabled(enabled: Bool): Unit {
        getAuthStorage().saveBiometricEnabled(enabled)
        let enStr = "${enabled}"
        Hilog.info(0, "CjTelegram", "[AppLockService] Biometric unlock: %{public}s", [enStr])
    }

    /**
     * Record failed passcode attempt (delegate to AuthStorage).
     */
    public func recordFailedAttempt(): Unit {
        getAuthStorage().recordFailedAttempt()
    }
}
