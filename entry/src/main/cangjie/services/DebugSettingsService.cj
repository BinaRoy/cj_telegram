package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import std.time.DateTime
import ohos_app_cangjie_entry.core.mtproto.{MTProtoConfig, DataCenter, AuthKeyState, getMTProtoClient, resetGlobalClient}
import ohos_app_cangjie_entry.core.mtproto.SessionManager
import ohos_app_cangjie_entry.core.storage.getAuthStorage
import ohos_app_cangjie_entry.core.mtproto.ByteUtils

/**
 * Debug Settings Service — developer debug screen data
 *
 * Exposes MTProto connection status, DC info, session data, log buffer,
 * and actions: toggle test DC, clear auth, export logs.
 *
 * iOS sources: DebugController.swift, DebugAccountsController.swift
 */
private var _debugSettingsServiceInstance: Option<DebugSettingsService> = None

public func getDebugSettingsService(): DebugSettingsService {
    match (_debugSettingsServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = DebugSettingsService()
            _debugSettingsServiceInstance = Some(inst)
            return inst
    }
}

/**
 * DC 状态条目（用于 UI 列表）
 */
public class DcStatusEntry {
    public var dcId: Int64 = 0
    public var host: String = ""
    public var port: UInt16 = 0
    public var isTest: Bool = false
    public var isConnected: Bool = false
    public var hasAuthKey: Bool = false
}

public class DebugSettingsService {
    private var logBuffer = ArrayList<String>()
    private let maxLogLines: Int64 = 500

    /**
     * 获取当前 DC ID
     */
    public func getCurrentDcId(): Int64 {
        try {
            let client = getMTProtoClient()
            return client.getCurrentDcId()
        } catch (_e: Exception) {
            return -1
        }
    }

    /**
     * 获取连接状态（传输层是否已连接）
     */
    public func isTransportConnected(): Bool {
        try {
            let client = getMTProtoClient()
            return client.isTransportConnected()
        } catch (_e: Exception) {
            return false
        }
    }

    /**
     * 是否有认证密钥
     */
    public func hasAuthKey(): Bool {
        try {
            let client = getMTProtoClient()
            return client.hasAuthKey()
        } catch (_e: Exception) {
            return false
        }
    }

    /**
     * 获取 AuthKey 状态字符串
     */
    public func getAuthKeyStateString(): String {
        try {
            let client = getMTProtoClient()
            let session = client.getCurrentSession()
            match (session.authKeyState) {
                case AuthKeyState.None_ => return "None"
                case AuthKeyState.Creating => return "Creating"
                case AuthKeyState.Created => return "Created"
                case AuthKeyState.Registered => return "Registered"
            }
        } catch (_e: Exception) {
            return "Unknown"
        }
    }

    /**
     * 获取 AuthKeyId 十六进制字符串（若有）
     */
    public func getAuthKeyIdHex(): String {
        try {
            let client = getMTProtoClient()
            let session = client.getCurrentSession()
            match (session.authKeyId) {
                case Some(id) => return ByteUtils.toHex(id)
                case None => return "-"
            }
        } catch (_e: Exception) {
            return "-"
        }
    }

    /**
     * 是否使用测试 DC
     */
    public func isUseTestDc(): Bool {
        return MTProtoConfig.USE_TEST_DC
    }

    /**
     * 切换 USE_TEST_DC（需重启应用生效）
     */
    public func setUseTestDc(enabled: Bool): Unit {
        MTProtoConfig.USE_TEST_DC = enabled
        let val = if (enabled) { "true" } else { "false" }
        this.appendLog("USE_TEST_DC set to " + val)
    }

    /**
     * 获取已知 DC 列表及连接状态
     */
    public func getKnownDcs(): ArrayList<DcStatusEntry> {
        let result = ArrayList<DcStatusEntry>()
        let dcs = MTProtoConfig.getDataCenters()
        let currentDcId = this.getCurrentDcId()
        let mainConnected = this.isTransportConnected()
        let mainHasAuth = this.hasAuthKey()

        for (dc in dcs) {
            let entry = DcStatusEntry()
            entry.dcId = dc.id
            entry.host = dc.host
            entry.port = dc.port
            entry.isTest = dc.isTest
            entry.isConnected = (dc.id == currentDcId) && mainConnected
            entry.hasAuthKey = (dc.id == currentDcId) && mainHasAuth
            result.add(entry)
        }
        return result
    }

    /**
     * 获取当前会话信息（用户 ID、手机号）
     */
    public func getSessionInfo(): (String, String) {
        match (getAuthStorage().getUserData()) {
            case Some(user) =>
                let userIdStr = if (user.id != 0) { "${user.id}" } else { "-" }
                let phoneStr = if (user.phone.size > 0) { "+${user.phone}" } else { "-" }
                return (userIdStr, phoneStr)
            case None =>
                return ("-", "-")
        }
    }

    /**
     * 清除认证数据（logout + 清除存储 + SessionManager）
     */
    public func clearAuthData(): Unit {
        getRealAuthService().logout()
        SessionManager.clearAllSessions()
        resetGlobalClient()
        this.appendLog("Auth data cleared")
    }

    /**
     * 追加日志到缓冲区
     */
    public func appendLog(msg: String): Unit {
        let ts = DateTime.now().toUnixTimeStamp().toMilliseconds()
        let line = "[${ts}] ${msg}"
        logBuffer.add(line)
        if (logBuffer.size > maxLogLines) {
            logBuffer.remove(0..1)
        }
    }

    /**
     * 读取日志缓冲区内容
     */
    public func readLogs(): String {
        if (logBuffer.size == 0) {
            return "(no logs)"
        }
        var result = ""
        for (line in logBuffer) {
            result = result + line + "\n"
        }
        return result
    }

    /**
     * 清空日志缓冲区
     */
    public func clearLogs(): Unit {
        logBuffer = ArrayList<String>()
    }

    /**
     * 导出日志（返回可复制的字符串）
     */
    public func exportLogs(): String {
        let header = "=== CJ Telegram Debug Log ===\n"
        let connStr = if (this.isTransportConnected()) { "true" } else { "false" }
        let authStr = if (this.hasAuthKey()) { "true" } else { "false" }
        let testStr = if (this.isUseTestDc()) { "true" } else { "false" }
        let header2 = "DC: " + "${this.getCurrentDcId()}" + ", Connected: " + connStr + ", AuthKey: " + authStr + "\n"
        let header3 = "USE_TEST_DC: " + testStr + "\n"
        let (userId, phone) = this.getSessionInfo()
        let header4 = "User: " + userId + ", Phone: " + phone + "\n"
        let header5 = "---\n"
        return header + header2 + header3 + header4 + header5 + this.readLogs()
    }
}
