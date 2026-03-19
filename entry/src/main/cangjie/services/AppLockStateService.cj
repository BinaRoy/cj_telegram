package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.storage.getAuthStorage
import ohos_app_cangjie_entry.utils.getLocalAuthManager
import std.time.DateTime

/**
 * App Lock State Service (app_lock_state)
 *
 * Manages app lock state: locked/unlocked, lockout timer, auto-lock timeout.
 * Works with AuthStorage for passcode verification (no duplication).
 * Tracks app background/foreground for auto-lock.
 *
 * iOS reference: AppLockState.swift
 */

private var _appLockStateServiceInstance: Option<AppLockStateService> = None

public func getAppLockStateService(): AppLockStateService {
    match (_appLockStateServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = AppLockStateService()
            _appLockStateServiceInstance = Some(inst)
            return inst
    }
}

public class AppLockStateService {
    private var _isLocked: Bool = false
    private var _lockError: String = ""
    private var _showBiometricButton: Bool = false
    private var lastForegroundTimestamp: Int64 = 0

    /**
     * Check if app is currently locked.
     */
    public func isLocked(): Bool {
        let storage = getAuthStorage()
        if (!storage.hasPasscode()) {
            return false
        }
        return this._isLocked
    }

    public func getLockError(): String {
        return this._lockError
    }

    public func getShowBiometricButton(): Bool {
        return this._showBiometricButton
    }

    /**
     * Check if passcode lockout is active (too many failed attempts).
     */
    public func isLockoutActive(): Bool {
        return getAuthStorage().isLockedOut()
    }

    /**
     * Get remaining lockout seconds.
     */
    public func getLockoutRemainingSeconds(): Int32 {
        return getAuthStorage().getLockoutRemainingSeconds()
    }

    /**
     * Check if app should lock when coming to foreground (auto-lock timeout elapsed).
     */
    public func shouldLockOnForeground(): Bool {
        let storage = getAuthStorage()
        if (!storage.hasPasscode()) {
            return false
        }
        let minutes = storage.getAutoLockMinutes()
        if (minutes <= 0) {
            return false
        }
        if (this.lastForegroundTimestamp <= 0) {
            return true
        }
        let now = DateTime.now().toUnixTimeStamp().toSeconds()
        let elapsedSeconds = now - this.lastForegroundTimestamp
        let thresholdSeconds = Int64(minutes) * 60
        return elapsedSeconds >= thresholdSeconds
    }

    /**
     * Call when app goes to background. Records timestamp for auto-lock.
     */
    public func notifyAppWentToBackground(): Unit {
        let storage = getAuthStorage()
        if (!storage.hasPasscode()) {
            return
        }
        this.lastForegroundTimestamp = DateTime.now().toUnixTimeStamp().toSeconds()
        Hilog.info(0, "CjTelegram", "[AppLockStateService] App went to background, timestamp=${this.lastForegroundTimestamp}")
    }

    /**
     * Call when app comes to foreground. Locks if auto-lock timeout elapsed.
     */
    public func notifyAppCameToForeground(): Unit {
        let storage = getAuthStorage()
        if (!storage.hasPasscode()) {
            return
        }
        if (this.shouldLockOnForeground()) {
            this.lock()
            Hilog.info(0, "CjTelegram", "[AppLockStateService] Auto-lock triggered on foreground")
        }
    }

    /**
     * Lock the app. Call when passcode is enabled and app should show lock screen.
     */
    public func lock(): Unit {
        let storage = getAuthStorage()
        if (!storage.hasPasscode()) {
            return
        }
        this._isLocked = true
        this._lockError = ""
        this._showBiometricButton = getLocalAuthManager().isBiometricAvailable() && storage.getBiometricEnabled()
        Hilog.info(0, "CjTelegram", "[AppLockStateService] App locked")
    }

    /**
     * Unlock the app.
     */
    public func unlock(): Unit {
        this._isLocked = false
        this._lockError = ""
        Hilog.info(0, "CjTelegram", "[AppLockStateService] App unlocked")
    }

    /**
     * Verify passcode and unlock if correct. Uses AuthStorage.verifyPasscode.
     * @return true if verification succeeded
     */
    public func verifyAndUnlock(code: String): Bool {
        let storage = getAuthStorage()
        if (storage.verifyPasscode(code)) {
            this.unlock()
            return true
        }
        return false
    }

    /**
     * Record failed passcode attempt (delegate to AuthStorage).
     */
    public func recordFailedAttempt(): Unit {
        getAuthStorage().recordFailedAttempt()
    }

    /**
     * Set lock error message for UI display.
     */
    public func setLockError(msg: String): Unit {
        this._lockError = msg
    }

    /**
     * Initialize lock state on app start. Call from EntryView.aboutToAppear.
     * If passcode is enabled, locks the app.
     */
    public func initializeLockState(): Unit {
        let storage = getAuthStorage()
        if (storage.hasPasscode()) {
            this.lock()
            Hilog.info(0, "CjTelegram", "[AppLockStateService] Initialized: lock screen shown")
        }
    }
}
