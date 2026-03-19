package ohos_app_cangjie_entry.core.mtproto

import std.collection.ArrayList
import std.collection.HashMap
import std.random.Random

/**
 * 数据中心信息
 * 
 * 对应 TelegramHarmony 的 MTProtoConfig.ets DataCenter
 */
public class DataCenter {
    public let id: Int64
    public let host: String
    public let port: UInt16
    public let isTest: Bool

    public init(id: Int64, host: String, port: UInt16, isTest!: Bool = false) {
        this.id = id
        this.host = host
        this.port = port
        this.isTest = isTest
    }
}

/**
 * 认证密钥状态
 */
public enum AuthKeyState {
    | None_
    | Creating
    | Created
    | Registered

    public func ordinal(): Int32 {
        match (this) {
            case None_ => 0
            case Creating => 1
            case Created => 2
            case Registered => 3
        }
    }

    public operator func ==(right: AuthKeyState): Bool {
        return this.ordinal() == right.ordinal()
    }

    public operator func !=(right: AuthKeyState): Bool {
        return this.ordinal() != right.ordinal()
    }
}

/**
 * 连接状态
 */
public enum ConnectionState {
    | Disconnected
    | Connecting
    | Connected
    | Updating
}

/**
 * MTProto 配置
 * 
 * 对应 TelegramHarmony 的 MTProtoConfig.ets MTProtoConfig
 */
public class MTProtoConfig {
    // Telegram API 凭证
    public static var USE_TEST_DC: Bool = false
    
    // 生产环境凭证
    public static let PROD_API_ID: Int64 = 36487087
    public static let PROD_API_HASH: String = "0f10efe67b8be8191c2e88675f66508c"
    
    // 测试环境凭证（使用相同的）
    public static let TEST_API_ID: Int64 = 36487087
    public static let TEST_API_HASH: String = "0f10efe67b8be8191c2e88675f66508c"

    public static func getApiId(): Int64 {
        return if (USE_TEST_DC) { TEST_API_ID } else { PROD_API_ID }
    }

    public static func getApiHash(): String {
        return if (USE_TEST_DC) { TEST_API_HASH } else { PROD_API_HASH }
    }

    // 应用信息
    public static let APP_VERSION: String = "1.0.0"
    public static let DEVICE_MODEL: String = "Desktop"
    public static let SYSTEM_VERSION: String = "Other"
    public static let LANG_CODE: String = "zh"
    public static let SYSTEM_LANG_CODE: String = "zh-Hans"
    public static let LANG_PACK: String = ""

    // MTProto 协议层号
    public static let LAYER: Int32 = 214

    // 生产环境数据中心
    public static let PRODUCTION_DCS: Array<DataCenter> = [
        DataCenter(1, "149.154.175.53", 443),
        DataCenter(2, "149.154.167.50", 443),
        DataCenter(3, "149.154.175.100", 443),
        DataCenter(4, "149.154.167.91", 443),
        DataCenter(5, "91.108.56.130", 443)
    ]

    // 测试环境数据中心
    public static let TEST_DCS: Array<DataCenter> = [
        DataCenter(1, "149.154.175.10", 443, isTest: true),
        DataCenter(2, "149.154.167.40", 443, isTest: true),
        DataCenter(3, "149.154.175.117", 443, isTest: true)
    ]

    public static func getDataCenters(): Array<DataCenter> {
        return if (USE_TEST_DC) { TEST_DCS } else { PRODUCTION_DCS }
    }

    public static func getDefaultDC(): DataCenter {
        return getDataCenters()[0]
    }

    public static func getDCById(id: Int64): Option<DataCenter> {
        let dcs = getDataCenters()
        for (dc in dcs) {
            if (dc.id == id) {
                return Some(dc)
            }
        }
        return None
    }

    // 超时配置（毫秒）
    public static let CONNECTION_TIMEOUT: Int64 = 30000
    public static let REQUEST_TIMEOUT: Int64 = 60000
    public static let RECONNECT_INTERVAL: Int64 = 5000
    public static let MAX_RETRIES: Int64 = 5
}

/**
 * 会话信息
 * 
 * 对应 TelegramHarmony 的 MTProtoConfig.ets SessionInfo
 */
public class SessionInfo {
    public var dcId: Int64 = 1
    public var authKey: Option<Array<Byte>> = None
    public var authKeyId: Option<Array<Byte>> = None
    public var serverSalt: Option<Array<Byte>> = None
    public var sessionId: Option<Array<Byte>> = None
    public var seqNo: Int32 = 0
    public var lastMessageId: Int64 = 0
    public var authKeyState: AuthKeyState = AuthKeyState.None_
    public var isInitialized: Bool = false

    private static let _rand = Random()

    public init(dcId!: Int64 = 1) {
        this.dcId = dcId
    }

    public func generateSessionId() {
        let sid = Array<Byte>(8, repeat: 0)
        for (i in 0..8) {
            sid[i] = UInt8(_rand.nextUInt32() % 256)
        }
        this.sessionId = Some(sid)
    }

    public func generateMessageId(): Int64 {
        let now = DateTime.now().toUnixTimeStamp().toMilliseconds()
        let seconds = now / 1000
        let nanoseconds = (now % 1000) * 1000000
        var msgId: Int64 = seconds * 4294967296 + nanoseconds

        if (msgId <= this.lastMessageId) {
            this.lastMessageId = this.lastMessageId + 4
        } else {
            this.lastMessageId = msgId
        }

        return this.lastMessageId
    }

    public func getNextSeqNo(contentRelated: Bool): Int32 {
        var result = this.seqNo * 2
        if (contentRelated) {
            result += 1
            this.seqNo += 1
        }
        return result
    }

    public func isAuthenticated(): Bool {
        return this.authKeyState == AuthKeyState.Created ||
               this.authKeyState == AuthKeyState.Registered
    }
}

/**
 * 会话数据（用于持久化）
 */
public class SessionData {
    public var dcId: Int64 = 0
    public var authKey: Option<String> = None     // Base64 encoded
    public var authKeyId: Option<String> = None    // Base64 encoded
    public var serverSalt: Option<String> = None   // Base64 encoded
    public var sessionId: Option<String> = None    // Base64 encoded
    public var seqNo: Int32 = 0
    public var authKeyState: Int32 = 0
}

/**
 * 会话管理器
 * 
 * 对应 TelegramHarmony 的 MTProtoConfig.ets SessionManager
 */
public class SessionManager {
    private static var sessions = HashMap<Int64, SessionInfo>()
    private static var sessionLoaded: Bool = false
    private static var persistCallback: Option<(SessionInfo) -> Unit> = None
    private static var loadCallback: Option<() -> Option<SessionData>> = None

    public static func setPersistCallback(callback: (SessionInfo) -> Unit) {
        persistCallback = Some(callback)
    }

    public static func setLoadCallback(callback: () -> Option<SessionData>) {
        loadCallback = Some(callback)
    }

    public static func getSession(dcId: Int64): SessionInfo {
        if (sessions.contains(dcId)) {
            return sessions[dcId]
        }
        let session = SessionInfo(dcId: dcId)
        session.generateSessionId()
        sessions[dcId] = session
        return session
    }

    public static func restoreSession(dcId: Int64): Option<SessionInfo> {
        // 如果已经在内存中有有效会话
        if (sessions.contains(dcId)) {
            let existing = sessions[dcId]
            match (existing.authKey) {
                case Some(key) where key.size > 0 =>
                    return Some(existing)
                case _ => ()
            }
        }

        // 尝试从持久化存储加载
        if (!sessionLoaded) {
            match (loadCallback) {
                case Some(loader) =>
                    match (loader()) {
                        case Some(data) where data.dcId == dcId =>
                            match (data.authKey) {
                                case Some(authKeyB64) =>
                                    let session = SessionInfo(dcId: dcId)
                                    session.authKey = Some(Base64.decode(authKeyB64))
                                    match (data.authKeyId) {
                                        case Some(akId) => session.authKeyId = Some(Base64.decode(akId))
                                        case None => ()
                                    }
                                    match (data.serverSalt) {
                                        case Some(ss) => session.serverSalt = Some(Base64.decode(ss))
                                        case None => ()
                                    }
                                    session.authKeyState = authKeyStateFromInt(data.authKeyState)
                                    session.seqNo = 0
                                    session.generateSessionId()
                                    sessions[dcId] = session
                                    sessionLoaded = true
                                    return Some(session)
                                case None => ()
                            }
                        case _ => ()
                    }
                case None => ()
            }
        }

        sessionLoaded = true
        return None
    }

    public static func saveSession(session: SessionInfo) {
        sessions[session.dcId] = session
        match (persistCallback) {
            case Some(callback) =>
                match (session.authKey) {
                    case Some(_) => callback(session)
                    case None => ()
                }
            case None => ()
        }
    }

    public static func clearAllSessions() {
        sessions = HashMap<Int64, SessionInfo>()
        sessionLoaded = false
    }

    public static func exportSessionData(session: SessionInfo): SessionData {
        let data = SessionData()
        data.dcId = session.dcId
        match (session.authKey) {
            case Some(ak) => data.authKey = Some(Base64.encode(ak))
            case None => ()
        }
        match (session.authKeyId) {
            case Some(akId) => data.authKeyId = Some(Base64.encode(akId))
            case None => ()
        }
        match (session.serverSalt) {
            case Some(ss) => data.serverSalt = Some(Base64.encode(ss))
            case None => ()
        }
        match (session.sessionId) {
            case Some(sid) => data.sessionId = Some(Base64.encode(sid))
            case None => ()
        }
        data.seqNo = session.seqNo
        data.authKeyState = authKeyStateToInt(session.authKeyState)
        return data
    }
}

func authKeyStateToInt(state: AuthKeyState): Int32 {
    match (state) {
        case AuthKeyState.None_ => 0
        case AuthKeyState.Creating => 1
        case AuthKeyState.Created => 2
        case AuthKeyState.Registered => 3
    }
}

func authKeyStateFromInt(value: Int32): AuthKeyState {
    match (value) {
        case 0 => AuthKeyState.None_
        case 1 => AuthKeyState.Creating
        case 2 => AuthKeyState.Created
        case 3 => AuthKeyState.Registered
        case _ => AuthKeyState.None_
    }
}

/**
 * Base64 编解码工具
 */
public class Base64 {
    private static let CHARS: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

    public static func encode(data: Array<Byte>): String {
        let chars = CHARS.toRuneArray()
        var result = ""
        let len = data.size
        var i: Int64 = 0
        while (i < len) {
            let a = UInt32(UInt8(data[i]))
            let b: UInt32 = if (i + 1 < len) { UInt32(UInt8(data[i + 1])) } else { 0 }
            let c: UInt32 = if (i + 2 < len) { UInt32(UInt8(data[i + 2])) } else { 0 }

            let bitmap = (a << 16) | (b << 8) | c

            result += String(chars[Int64((bitmap >> 18) & 63)])
            result += String(chars[Int64((bitmap >> 12) & 63)])
            result += if (i + 1 < len) { String(chars[Int64((bitmap >> 6) & 63)]) } else { "=" }
            result += if (i + 2 < len) { String(chars[Int64(bitmap & 63)]) } else { "=" }

            i += 3
        }
        return result
    }

    /**
     * Base64URL 编码（用于 tg://login?token=xxx，无填充，- 和 _ 替代 + 和 /）
     */
    public static func encodeBase64Url(data: Array<Byte>): String {
        let standard = encode(data)
        var result = ""
        for (ch in standard.toRuneArray()) {
            let s = String(ch)
            if (s == "+") {
                result += "-"
            } else if (s == "/") {
                result += "_"
            } else if (s != "=") {
                result += s
            }
        }
        return result
    }

    /**
     * Base64URL 解码（- 和 _ 转回 + 和 / 后解码）
     */
    public static func decodeBase64Url(input: String): Array<Byte> {
        var normalized = ""
        for (ch in input.toRuneArray()) {
            let s = String(ch)
            if (s == "-") {
                normalized += "+"
            } else if (s == "_") {
                normalized += "/"
            } else {
                normalized += s
            }
        }
        let padLen = 4 - (normalized.size % 4)
        if (padLen < 4) {
            for (_i in 0..padLen) {
                normalized += "="
            }
        }
        return decode(normalized)
    }

    public static func decode(base64: String): Array<Byte> {
        let chars = CHARS.toRuneArray()
        var padding: Int64 = 0
        if (base64.endsWith("==")) {
            padding = 2
        } else if (base64.endsWith("=")) {
            padding = 1
        }

        let rawLen = base64.size
        let outLen = (rawLen * 3 / 4) - padding
        let result = Array<Byte>(outLen, repeat: 0)
        let inputChars = base64.toRuneArray()

        var j: Int64 = 0
        var i: Int64 = 0
        while (i < rawLen && j < outLen) {
            let c0 = inputChars[i]
            let c1 = inputChars[i + 1]
            let c2 = inputChars[i + 2]
            let c3 = inputChars[i + 3]

            let a = charIndex(chars, c0)
            let b = charIndex(chars, c1)
            let c = if (String(c2) == "=") { 0 } else { charIndex(chars, c2) }
            let d = if (String(c3) == "=") { 0 } else { charIndex(chars, c3) }

            let bitmap = (a << 18) | (b << 12) | (c << 6) | d

            if (j < outLen) {
                result[j] = UInt8((bitmap >> 16) & 0xFF)
                j++
            }
            if (j < outLen && String(c2) != "=") {
                result[j] = UInt8((bitmap >> 8) & 0xFF)
                j++
            }
            if (j < outLen && String(c3) != "=") {
                result[j] = UInt8(bitmap & 0xFF)
                j++
            }

            i += 4
        }
        return result
    }

    private static func charIndex(chars: Array<Rune>, ch: Rune): Int64 {
        for (i in 0..chars.size) {
            if (chars[i] == ch) {
                return i
            }
        }
        return 0
    }
}
