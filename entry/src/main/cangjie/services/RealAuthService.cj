package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.*
import ohos_app_cangjie_entry.core.storage.*
import std.collection.ArrayList
import std.math.numeric.BigInt
/**
 * 真实认证服务
 * 
 * 对应 TelegramHarmony 的 RealServiceAdapter.ets 认证部分
 * 使用 MTProto 客户端进行真实的 Telegram 认证
 */

/**
 * 认证状态
 */
public enum RealAuthState {
    | Unauthorized
    | WaitingCode
    | WaitingSignUp
    | WaitingPassword
    | WaitingPasswordRecovery
    | AwaitingAccountReset
    | Authorized
}

/**
 * 认证回调
 */
public interface AuthServiceCallback {
    func onAuthStateChanged(state: RealAuthState): Unit
    func onCodeSent(phoneCodeHash: String, codeType: SentCodeType): Unit
    func onAuthorized(user: UserResponse): Unit
    func onError(code: Int32, message: String): Unit
    func onPasswordRecoveryEmailSent(emailPattern: String): Unit
}

private var _realAuthServiceInstance: Option<RealAuthService> = None

public func getRealAuthService(): RealAuthService {
    match (_realAuthServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = RealAuthService()
            _realAuthServiceInstance = Some(inst)
            return inst
    }
}

public class RealAuthService {
    private var state: RealAuthState = RealAuthState.Unauthorized
    private var phoneCodeHash: String = ""
    private var phoneNumber: String = ""
    private var callback: Option<AuthServiceCallback> = None
    private var currentUser: Option<UserResponse> = None
    private var lastErrorMessage: String = ""
    private var lastErrorCode: Int32 = 0
    private var recoveryEmailPattern: String = ""
    private var accountResetWaitSeconds: Int32 = 0
    private var codeTimeoutSeconds: Int32 = 60

    public func setCallback(callback: AuthServiceCallback) {
        this.callback = Some(callback)
    }

    public func getState(): RealAuthState {
        return this.state
    }

    public func getCurrentUser(): Option<UserResponse> {
        return this.currentUser
    }

    public func getLastError(): String {
        return this.lastErrorMessage
    }

    public func getLastErrorCode(): Int32 {
        return this.lastErrorCode
    }

    public func getRecoveryEmailPattern(): String {
        return this.recoveryEmailPattern
    }

    public func getAccountResetWaitSeconds(): Int32 {
        return this.accountResetWaitSeconds
    }

    public func getCodeTimeoutSeconds(): Int32 {
        return this.codeTimeoutSeconds
    }

    /**
     * 初始化 MTProto 客户端
     * 应在 spawn 中调用
     * 
     * 重要：在初始化 MTProto client 之前，先尝试从持久化存储恢复会话。
     * 这样 client.initialize() 就不会创建新的 auth key，而是使用已恢复的。
     */
    public func initializeClient(): Unit {
        Hilog.info(0, "CjTelegram", "[RealAuthService] Initializing MTProto client...")

        // 先尝试从持久化存储恢复会话到内存
        let storage = getAuthStorage()
        var restoredDcId: Int64 = -1
        if (storage.hasStoredLogin()) {
            match (storage.getSessionData()) {
                case Some(sessionData) =>
                    Hilog.info(0, "CjTelegram", "[RealAuthService] Pre-restoring session from persistent storage for DC${sessionData.dcId}")
                    let _ = SessionManager.restoreSession(sessionData.dcId)
                    restoredDcId = sessionData.dcId
                case None => ()
            }
        }

        // 使用恢复的 DC ID 初始化（避免创建新 auth key）
        let client = getMTProtoClient()
        if (restoredDcId > 0) {
            client.initialize(specificDcId: restoredDcId)
        } else {
            client.initialize()
        }
        Hilog.info(0, "CjTelegram", "[RealAuthService] MTProto client initialized")
    }

    /**
     * 尝试恢复登录
     * 
     * 注意：initializeClient() 已经预恢复了会话到 SessionManager，
     * 这里只需要检查持久化状态并设置登录状态。
     */
    public func tryRestoreLogin(): Bool {
        let storage = getAuthStorage()
        if (storage.hasStoredLogin()) {
            match (storage.getSessionData()) {
                case Some(sessionData) =>
                    Hilog.info(0, "CjTelegram", "[RealAuthService] Restoring login state for DC${sessionData.dcId}")
                    // 会话已在 initializeClient() 中预恢复到 SessionManager
                    // 这里确保会话在内存中（如果还没有的话）
                    let _ = SessionManager.restoreSession(sessionData.dcId)
                    this.state = RealAuthState.Authorized

                    // 恢复用户信息
                    match (storage.getUserData()) {
                        case Some(userData) =>
                            let user = UserResponse()
                            user.id = userData.id
                            user.firstName = userData.firstName
                            user.lastName = userData.lastName
                            user.username = userData.username
                            user.phone = userData.phone
                            user.isPremium = userData.isPremium
                            this.currentUser = Some(user)
                            Hilog.info(0, "CjTelegram", "[RealAuthService] User restored: ${userData.firstName}")
                        case None => ()
                    }

                    match (this.callback) {
                        case Some(cb) => cb.onAuthStateChanged(RealAuthState.Authorized)
                        case None => ()
                    }
                    return true
                case None => ()
            }
        }
        return false
    }

    /**
     * 发送验证码
     */
    public func sendCode(phoneNumber: String) {
        this.phoneNumber = phoneNumber
        this.lastErrorMessage = ""
        this.lastErrorCode = 0
        Hilog.info(0, "CjTelegram", "[RealAuthService] Sending code to ${phoneNumber}...")

        let client = getMTProtoClient()
        Hilog.info(0, "CjTelegram", "[RealAuthService] MTProto client ready, hasAuthKey: ${client.hasAuthKey()}")

        // 构造 auth.sendCode 请求
        let sendCode = AuthSendCode()
        sendCode.phoneNumber = phoneNumber
        Hilog.info(0, "CjTelegram", "[RealAuthService] AuthSendCode constructorId: ${sendCode.getConstructorId()}")

        let requestData = sendCode.toBytes()
        Hilog.info(0, "CjTelegram", "[RealAuthService] Request data size: ${requestData.size}")
        let responseData = client.sendRequest(requestData)
        Hilog.info(0, "CjTelegram", "[RealAuthService] Response data size: ${responseData.size}")

        if (responseData.size == 0) {
            notifyError(500, "No response from server")
            return
        }

        // 检查是否需要 DC 迁移
        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()

        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()

            // 处理 PHONE_MIGRATE_X
            if (errorMessage.startsWith("PHONE_MIGRATE_") || errorMessage.startsWith("NETWORK_MIGRATE_")) {
                let dcIdStr = extractDCId(errorMessage)
                Hilog.info(0, "CjTelegram", "[RealAuthService] === DC Migration Required ===")
                Hilog.info(0, "CjTelegram", "[RealAuthService] Migrating to DC${dcIdStr}...")
                client.migrateToDC(dcIdStr)
                Hilog.info(0, "CjTelegram", "[RealAuthService] Migration complete, retrying sendCode...")

                // 重试 sendCode
                let retryResponse = client.sendRequest(requestData)
                Hilog.info(0, "CjTelegram", "[RealAuthService] Retry response size: ${retryResponse.size}")
                if (retryResponse.size > 0) {
                    handleSendCodeResponse(retryResponse)
                } else {
                    notifyError(Int32(errorCode), "DC migration succeeded but retry failed")
                }
                return
            }

            notifyError(Int32(errorCode), errorMessage)
            return
        }

        // 回退到响应开头重新解析
        handleSendCodeResponse(responseData)
    }

    private func handleSendCodeResponse(data: Array<Byte>) {
        let response = AuthSentCodeResponse.deserialize(data)
        this.phoneCodeHash = response.phoneCodeHash
        this.state = RealAuthState.WaitingCode
        if (response.timeout > 0) {
            this.codeTimeoutSeconds = response.timeout
        }

        match (this.callback) {
            case Some(cb) =>
                cb.onCodeSent(response.phoneCodeHash, response.codeType)
                cb.onAuthStateChanged(RealAuthState.WaitingCode)
            case None => ()
        }

        Hilog.info(0, "CjTelegram", "[RealAuthService] Code sent, hash: ${response.phoneCodeHash}")
    }

    /**
     * 验证码登录
     */
    public func verifyCode(code: String) {
        Hilog.info(0, "CjTelegram", "[RealAuthService] Verifying code...")
        this.lastErrorMessage = ""
        this.lastErrorCode = 0

        let client = getMTProtoClient()

        let signIn = AuthSignIn()
        signIn.phoneNumber = this.phoneNumber
        signIn.phoneCodeHash = this.phoneCodeHash
        signIn.phoneCode = code

        let responseData = client.sendRequest(signIn.toBytes())
        Hilog.info(0, "CjTelegram", "[RealAuthService] verifyCode response size: ${responseData.size}")

        if (responseData.size == 0) {
            notifyError(500, "No response from server")
            return
        }

        // 检查是否为 RPC 错误
        let checkD = TLDeserializer(responseData)
        let checkConstructor = checkD.readUInt32()
        if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
            let errorCode = checkD.readInt32()
            let errorMessage = checkD.readString()
            Hilog.info(0, "CjTelegram", "[RealAuthService] verifyCode RPC Error: ${errorCode} - ${errorMessage}")
            
            // SESSION_PASSWORD_NEEDED: 账号开启了 2FA，需要输入密码
            if (errorMessage == "SESSION_PASSWORD_NEEDED") {
                Hilog.info(0, "CjTelegram", "[RealAuthService] 2FA password required")
                this.state = RealAuthState.WaitingPassword
                match (this.callback) {
                    case Some(cb) => cb.onAuthStateChanged(RealAuthState.WaitingPassword)
                    case None => ()
                }
                return
            }
            
            notifyError(Int32(errorCode), errorMessage)
            return
        }

        // 正常响应，从头解析
        let authResponse = AuthAuthorizationResponse.deserialize(responseData)

        if (authResponse.signUpRequired) {
            this.state = RealAuthState.WaitingSignUp
            match (this.callback) {
                case Some(cb) => cb.onAuthStateChanged(RealAuthState.WaitingSignUp)
                case None => ()
            }
            return
        }

        match (authResponse.user) {
            case Some(user) =>
                this.currentUser = Some(user)
                this.state = RealAuthState.Authorized
                saveAuthData(user)
                match (this.callback) {
                    case Some(cb) =>
                        cb.onAuthorized(user)
                        cb.onAuthStateChanged(RealAuthState.Authorized)
                    case None => ()
                }
                Hilog.info(0, "CjTelegram", "[RealAuthService] Authorized as ${user.firstName}")
            case None =>
                notifyError(500, "No user in authorization response")
        }
    }

    /**
     * 注册新用户
     */
    public func signUp(firstName: String, lastName: String) {
        Hilog.info(0, "CjTelegram", "[RealAuthService] Signing up...")
        this.lastErrorMessage = ""
        this.lastErrorCode = 0

        let client = getMTProtoClient()

        let signup = AuthSignUp()
        signup.phoneNumber = this.phoneNumber
        signup.phoneCodeHash = this.phoneCodeHash
        signup.firstName = firstName
        signup.lastName = lastName

        let responseData = client.sendRequest(signup.toBytes())
        Hilog.info(0, "CjTelegram", "[RealAuthService] signUp response size: ${responseData.size}")

        if (responseData.size == 0) {
            notifyError(500, "No response from server")
            return
        }

        // 检查是否为 RPC 错误
        let checkD = TLDeserializer(responseData)
        let checkConstructor = checkD.readUInt32()
        if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
            let errorCode = checkD.readInt32()
            let errorMessage = checkD.readString()
            Hilog.info(0, "CjTelegram", "[RealAuthService] signUp RPC Error: ${errorCode} - ${errorMessage}")
            notifyError(Int32(errorCode), errorMessage)
            return
        }

        let authResponse = AuthAuthorizationResponse.deserialize(responseData)
        match (authResponse.user) {
            case Some(user) =>
                this.currentUser = Some(user)
                this.state = RealAuthState.Authorized
                saveAuthData(user)
                match (this.callback) {
                    case Some(cb) =>
                        cb.onAuthorized(user)
                        cb.onAuthStateChanged(RealAuthState.Authorized)
                    case None => ()
                }
            case None =>
                notifyError(500, "SignUp failed")
        }
    }

    /**
     * 退出登录
     */
    public func logout() {
        Hilog.info(0, "CjTelegram", "[RealAuthService] Logging out...")

        let client = getMTProtoClient()
        let logoutReq = AuthLogOut()
        let _ = client.sendRequest(logoutReq.toBytes())

        this.state = RealAuthState.Unauthorized
        this.currentUser = None
        this.phoneCodeHash = ""

        // 清除存储
        let storage = getAuthStorage()
        storage.clearAll()
        SessionManager.clearAllSessions()

        match (this.callback) {
            case Some(cb) => cb.onAuthStateChanged(RealAuthState.Unauthorized)
            case None => ()
        }
    }

    /**
     * 2FA 密码验证 (SRP 6a)
     * 
     * 流程:
     * 1. 调用 account.getPassword 获取 SRP 参数
     * 2. 使用 SRP 6a 协议计算 InputCheckPasswordSRP
     * 3. 调用 auth.checkPassword 完成登录
     */
    public func checkPassword(password: String) {
        Hilog.info(0, "CjTelegram", "[RealAuthService] checkPassword: starting 2FA verification...")
        this.lastErrorMessage = ""
        this.lastErrorCode = 0

        let client = getMTProtoClient()

        // Step 1: account.getPassword
        Hilog.info(0, "CjTelegram", "[RealAuthService] Calling account.getPassword...")
        let getPasswordReq = AccountGetPassword()
        let getPasswordData = client.sendRequest(getPasswordReq.toBytes())

        if (getPasswordData.size == 0) {
            notifyError(500, "No response from account.getPassword")
            return
        }

        // Check for RPC error
        let checkD = TLDeserializer(getPasswordData)
        let checkCtor = checkD.readUInt32()
        if (checkCtor == TLConstructors.RPC_ERROR || checkCtor == 0x2144ca19) {
            let errorCode = checkD.readInt32()
            let errorMessage = checkD.readString()
            Hilog.info(0, "CjTelegram", "[RealAuthService] account.getPassword error: ${errorCode} ${errorMessage}")
            notifyError(Int32(errorCode), errorMessage)
            return
        }

        let passwordInfo = AccountPasswordResponse.deserialize(getPasswordData)
        if (!passwordInfo.hasPassword) {
            Hilog.info(0, "CjTelegram", "[RealAuthService] Account does not have 2FA password")
            notifyError(400, "Account does not have 2FA enabled")
            return
        }

        if (passwordInfo.algoP.size == 0 || passwordInfo.srpB.size == 0) {
            Hilog.info(0, "CjTelegram", "[RealAuthService] Missing SRP parameters")
            notifyError(400, "Invalid SRP parameters from server")
            return
        }

        // Step 2: SRP 6a computation
        Hilog.info(0, "CjTelegram", "[RealAuthService] Computing SRP...")
        let srpResult = computeSRP(
            password,
            passwordInfo.algoG,
            passwordInfo.algoP,
            passwordInfo.algoSalt1,
            passwordInfo.algoSalt2,
            passwordInfo.srpB,
            passwordInfo.srpId
        )

        if (srpResult.srpA.size == 0) {
            Hilog.info(0, "CjTelegram", "[RealAuthService] SRP computation failed")
            notifyError(500, "SRP computation failed")
            return
        }

        // Step 3: auth.checkPassword
        Hilog.info(0, "CjTelegram", "[RealAuthService] Calling auth.checkPassword...")
        let checkPasswordReq = AuthCheckPassword()
        checkPasswordReq.password = srpResult

        let responseData = client.sendRequest(checkPasswordReq.toBytes())
        if (responseData.size == 0) {
            notifyError(500, "No response from auth.checkPassword")
            return
        }

        // Check for RPC error
        let respD = TLDeserializer(responseData)
        let respCtor = respD.readUInt32()
        if (respCtor == TLConstructors.RPC_ERROR || respCtor == 0x2144ca19) {
            let errorCode = respD.readInt32()
            let errorMessage = respD.readString()
            Hilog.info(0, "CjTelegram", "[RealAuthService] auth.checkPassword error: ${errorCode} ${errorMessage}")
            notifyError(Int32(errorCode), errorMessage)
            return
        }

        // Parse auth.Authorization
        let authResponse = AuthAuthorizationResponse.deserialize(responseData)
        match (authResponse.user) {
            case Some(user) =>
                this.currentUser = Some(user)
                this.state = RealAuthState.Authorized
                saveAuthData(user)
                match (this.callback) {
                    case Some(cb) =>
                        cb.onAuthorized(user)
                        cb.onAuthStateChanged(RealAuthState.Authorized)
                    case None => ()
                }
                Hilog.info(0, "CjTelegram", "[RealAuthService] 2FA auth successful: ${user.firstName}")
            case None =>
                notifyError(500, "No user in 2FA authorization response")
        }
    }

    /**
     * SRP 6a 计算
     * 
     * Telegram 使用 passwordKdfAlgoSHA256SHA256PBKDF2HMACSHA512iter100000SHA256ModPow:
     * 
     * H(data) = SHA256(data)
     * SH(data, salt) = H(salt | data | salt)
     * PH1(password, salt1, salt2) = SH(SH(password, salt1), salt2)
     * PH2(password, salt1, salt2) = SH(PBKDF2(PH1, salt1, 100000), salt2)
     * 
     * x = PH2(password, salt1, salt2)
     * v = pow(g, x) mod p
     * k = H(p | g_padded)
     * 
     * a = random 256 bytes (private key)
     * g_a = pow(g, a) mod p
     * u = H(g_a | g_b)
     * 
     * k_v = k * v mod p
     * t = (g_b - k_v) mod p
     * s_a = pow(t, a + u*x) mod p
     * k_a = H(s_a)
     * 
     * M1 = H(H(p) XOR H(g_padded) | H(salt1) | H(salt2) | g_a | g_b | k_a)
     */
    private func computeSRP(password: String, g: Int32, p: Array<Byte>, salt1: Array<Byte>, salt2: Array<Byte>, srpB: Array<Byte>, srpId: Int64): InputCheckPasswordSRP {
        let result = InputCheckPasswordSRP()
        result.srpId = srpId

        let passwordBytes = stringToUtf8(password)
        let pLen = p.size

        // SH(data, salt) = SHA256(salt | data | salt)
        // PH1 = SH(SH(password, salt1), salt2)
        let sh1 = SHA256.hash(ByteUtils.concat3(salt1, passwordBytes, salt1))
        let ph1 = SHA256.hash(ByteUtils.concat3(salt2, sh1, salt2))

        // PBKDF2-HMAC-SHA512(PH1, salt1, 100000) → 64 bytes
        Hilog.info(0, "CjTelegram", "[SRP] Starting PBKDF2 with 100000 iterations...")
        let pbkdf2Result = PBKDF2SHA512.derive(ph1, salt1, 100000, 64)
        Hilog.info(0, "CjTelegram", "[SRP] PBKDF2 complete")

        // PH2 = SH(pbkdf2Result, salt2) = SHA256(salt2 | pbkdf2Result | salt2)
        let ph2 = SHA256.hash(ByteUtils.concat3(salt2, pbkdf2Result, salt2))

        // x = PH2
        let x = ph2

        // g as padded bytes (256 bytes, big-endian)
        let gPadded = Array<Byte>(pLen, repeat: 0)
        gPadded[pLen - 1] = UInt8(g & 0xFF)
        if (g > 255) {
            gPadded[pLen - 2] = UInt8((g >> 8) & 0xFF)
        }

        // k = H(p | g_padded)
        let k = SHA256.hash(ByteUtils.concat2(p, gPadded))

        // a = random 256 bytes (private key)
        let a = ByteUtils.randomBytes(pLen)

        // g_a = pow(g, a) mod p
        let gA = BigIntMath.modPow(gPadded, a, p)

        // g_b = srpB
        let gB = srpB

        // u = H(g_a | g_b)
        let u = SHA256.hash(ByteUtils.concat2(gA, gB))

        // SRP calculation using BigInt
        let pBig = BigIntMath.bytesToBigInt(p)
        let gBBig = BigIntMath.bytesToBigInt(gB)
        let kBig = BigIntMath.bytesToBigInt(k)
        let xBig = BigIntMath.bytesToBigInt(x)
        let aBig = BigIntMath.bytesToBigInt(a)
        let uBig = BigIntMath.bytesToBigInt(u)

        // v = pow(g, x) mod p
        let vBig = BigIntMath.bytesToBigInt(gPadded).modPow(xBig, m: pBig)

        // k_v = (k * v) mod p
        let kvBig = (kBig * vBig) % pBig

        // t = (g_b - k_v) mod p ; if < 0 add p
        var tBig = gBBig - kvBig
        if (tBig < BigInt(0)) {
            tBig = tBig + pBig
        }
        tBig = tBig % pBig

        // s_a = pow(t, a + u*x) mod p
        let auxBig = aBig + uBig * xBig
        let sABig = tBig.modPow(auxBig, m: pBig)

        // k_a = H(s_a)
        let sABytes = BigIntMath.bigIntToBytes(sABig, pLen)
        let kA = SHA256.hash(sABytes)

        // M1 = H( H(p) XOR H(g_padded) | H(salt1) | H(salt2) | g_a | g_b | k_a )
        let hP = SHA256.hash(p)
        let hG = SHA256.hash(gPadded)
        let hPxorG = ByteUtils.xor(hP, hG)
        let hSalt1 = SHA256.hash(salt1)
        let hSalt2 = SHA256.hash(salt2)

        let m1Input = ArrayList<Array<Byte>>()
        m1Input.add(hPxorG)
        m1Input.add(hSalt1)
        m1Input.add(hSalt2)
        m1Input.add(gA)
        m1Input.add(gB)
        m1Input.add(kA)
        let m1Data = ByteUtils.concat(m1Input)
        let m1 = SHA256.hash(m1Data)

        result.srpA = gA
        result.srpM1 = m1

        Hilog.info(0, "CjTelegram", "[SRP] Computation complete: A=${gA.size}B, M1=${m1.size}B")
        return result
    }

    /**
     * 将字符串转为 UTF-8 字节数组
     */
    private func stringToUtf8(s: String): Array<Byte> {
        let runes = s.toRuneArray()
        let bytes = ArrayList<Byte>()
        for (r in runes) {
            let code = UInt32(r)
            if (code < 0x80) {
                bytes.add(UInt8(code))
            } else if (code < 0x800) {
                bytes.add(UInt8(0xC0 | (code >> 6)))
                bytes.add(UInt8(0x80 | (code & 0x3F)))
            } else if (code < 0x10000) {
                bytes.add(UInt8(0xE0 | (code >> 12)))
                bytes.add(UInt8(0x80 | ((code >> 6) & 0x3F)))
                bytes.add(UInt8(0x80 | (code & 0x3F)))
            } else {
                bytes.add(UInt8(0xF0 | (code >> 18)))
                bytes.add(UInt8(0x80 | ((code >> 12) & 0x3F)))
                bytes.add(UInt8(0x80 | ((code >> 6) & 0x3F)))
                bytes.add(UInt8(0x80 | (code & 0x3F)))
            }
        }
        let result = Array<Byte>(bytes.size, repeat: 0)
        for (i in 0..bytes.size) {
            result[i] = bytes[i]
        }
        return result
    }

    // ==================== Phase P4-6: 2FA 设置辅助方法 ====================

    /**
     * 获取当前 2FA 密码参数
     * 返回 AccountPasswordResponse（含 SRP 参数、hint、hasPassword 等）
     */
    public func getPasswordInfo(): AccountPasswordResponse {
        let client = getMTProtoClient()
        let req = AccountGetPassword()
        let data = client.sendRequest(req.toBytes())
        if (data.size == 0) {
            return AccountPasswordResponse()
        }
        // Check RPC error
        if (data.size >= 4) {
            let checkD = TLDeserializer(data)
            let checkCtor = checkD.readUInt32()
            if (checkCtor == 0x2144ca19) {
                return AccountPasswordResponse()
            }
        }
        return AccountPasswordResponse.deserialize(data)
    }

    /**
     * 计算新密码的 verifier (v = g^x mod p)
     * 用于 account.updatePasswordSettings 的 new_password_hash 字段
     */
    public func computeNewPasswordHash(password: String, g: Int32, p: Array<Byte>, salt1: Array<Byte>, salt2: Array<Byte>): Array<Byte> {
        let passwordBytes = stringToUtf8(password)
        let pLen = p.size

        // SH(data, salt) = SHA256(salt | data | salt)
        // PH1 = SH(SH(password, salt1), salt2)
        let sh1 = SHA256.hash(ByteUtils.concat3(salt1, passwordBytes, salt1))
        let ph1 = SHA256.hash(ByteUtils.concat3(salt2, sh1, salt2))

        // PBKDF2-HMAC-SHA512(PH1, salt1, 100000) → 64 bytes
        Hilog.info(0, "CjTelegram", "[2FA-Settings] Computing PBKDF2 for new password...")
        let pbkdf2Result = PBKDF2SHA512.derive(ph1, salt1, 100000, 64)

        // PH2 = SH(pbkdf2Result, salt2)
        let x = SHA256.hash(ByteUtils.concat3(salt2, pbkdf2Result, salt2))

        // g_padded
        let gPadded = Array<Byte>(pLen, repeat: 0)
        gPadded[pLen - 1] = UInt8(g & 0xFF)
        if (g > 255) {
            gPadded[pLen - 2] = UInt8((g >> 8) & 0xFF)
        }

        // v = g^x mod p (the verifier)
        let v = BigIntMath.modPow(gPadded, x, p)
        Hilog.info(0, "CjTelegram", "[2FA-Settings] New password hash computed: ${v.size} bytes")
        return v
    }

    /**
     * 计算当前密码的 SRP 证明（用于修改/删除密码时验证当前密码）
     */
    public func computeCurrentPasswordSRP(password: String): InputCheckPasswordSRP {
        let info = this.getPasswordInfo()
        if (!info.hasPassword) {
            return InputCheckPasswordSRP()
        }
        return this.computeSRP(
            password,
            info.algoG,
            info.algoP,
            info.algoSalt1,
            info.algoSalt2,
            info.srpB,
            info.srpId
        )
    }

    // ==================== Auth Transfer (QR Login) ====================

    /**
     * 导出登录 Token（用于 QR 码登录）
     * auth.exportLoginToken
     * 返回 token 字节数组，空表示失败；kind="migrateTo" 时需迁移 DC
     */
    public func exportLoginToken(exceptIds: ArrayList<Int64>): AuthLoginTokenResponse {
        let client = getMTProtoClient()
        let req = AuthExportLoginToken()
        req.exceptIds = exceptIds
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return AuthLoginTokenResponse()
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return AuthLoginTokenResponse()
        }
        return AuthLoginTokenResponse.deserialize(data)
    }

    /**
     * 接受扫描的登录 Token（QR 扫码后调用 auth.importLoginToken）
     * 扫码方调用此方法，传入从 QR 解码的 token 字节
     * @return true 表示登录成功
     */
    public func acceptLoginToken(token: Array<Byte>): Bool {
        let resp = this.importLoginToken(token)
        return resp.kind == "success"
    }

    /**
     * 完成 QR 登录（轮询 exportLoginToken 收到 loginTokenSuccess 时调用）
     * 保存会话、更新状态、通知回调
     */
    public func completeQrLogin(user: UserResponse): Unit {
        this.currentUser = Some(user)
        this.state = RealAuthState.Authorized
        saveAuthData(user)
        match (this.callback) {
            case Some(cb) =>
                cb.onAuthorized(user)
                cb.onAuthStateChanged(RealAuthState.Authorized)
            case None => ()
        }
        Hilog.info(0, "CjTelegram", "[RealAuthService] QR login complete: ${user.firstName}")
    }

    /**
     * 导入登录 Token（QR 扫码后 DC 不匹配时重定向用）
     * auth.importLoginToken
     */
    public func importLoginToken(token: Array<Byte>): AuthLoginTokenResponse {
        let client = getMTProtoClient()
        let req = AuthImportLoginToken()
        req.token = token
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return AuthLoginTokenResponse()
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return AuthLoginTokenResponse()
        }
        return AuthLoginTokenResponse.deserialize(data)
    }

    // ==================== Two-Step Recovery Email (resend) ====================

    /**
     * 重新发送两步验证恢复邮箱验证码
     * account.resendPasswordEmail
     */
    public func resendPasswordEmail(): Bool {
        let client = getMTProtoClient()
        let req = AccountResendPasswordEmail()
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return false
        }
        return ctor == TLConstructors.BOOL_TRUE
    }

    // ==================== Two-Step Verification: getTmpPassword ====================

    /**
     * 获取临时支付密码
     * account.getTmpPassword — 需先通过 SRP 验证当前 2FA 密码
     * @param period 有效期秒数，60–86400
     */
    public func getTmpPassword(password: String, period: Int32): AccountTmpPasswordResponse {
        let srp = this.computeCurrentPasswordSRP(password)
        if (srp.srpA.size == 0) {
            return AccountTmpPasswordResponse()
        }
        let client = getMTProtoClient()
        let req = AccountGetTmpPassword()
        req.password = srp
        req.period = if (period >= 60 && period <= 86400) { period } else { 86400 }
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return AccountTmpPasswordResponse()
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return AccountTmpPasswordResponse()
        }
        return AccountTmpPasswordResponse.deserialize(data)
    }

    // ==================== Phase P4-PasswordSetup: Reset / Decline / Confirm Email ====================

    /**
     * account.resetPassword — 发起 2FA 密码重置（需已登录）
     * 返回: ok | requestedWait(until_date) | failedWait(retry_date)
     */
    public func resetPassword(): AccountResetPasswordResponse {
        let client = getMTProtoClient()
        let req = AccountResetPassword()
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return AccountResetPasswordResponse()
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            let _ = d.readInt32()
            let msg = d.readString()
            Hilog.info(0, "CjTelegram", "[RealAuthService] resetPassword RPC error: ${msg}")
            return AccountResetPasswordResponse()
        }
        let resp = AccountResetPasswordResponse.deserialize(data)
        Hilog.info(0, "CjTelegram", "[RealAuthService] resetPassword result")
        return resp
    }

    /**
     * account.declinePasswordReset — 取消待处理的 2FA 密码重置
     */
    public func declinePasswordReset(): Bool {
        let client = getMTProtoClient()
        let req = AccountDeclinePasswordReset()
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return false
        }
        return ctor == 0x997275b5
    }

    /**
     * account.confirmPasswordEmail — 用邮件验证码确认恢复邮箱
     */
    public func confirmPasswordEmail(code: String): Bool {
        let client = getMTProtoClient()
        let req = AccountConfirmPasswordEmail()
        req.code = code
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            let _ = d.readInt32()
            this.lastErrorMessage = d.readString()
            this.lastErrorCode = 400
            return false
        }
        return ctor == 0x997275b5
    }

    /**
     * auth.requestPasswordRecovery — 请求恢复码（仅当用户未登录且已设置恢复邮箱时）
     * 成功时存储 email_pattern 到 recoveryEmailPattern，可通过 getRecoveryEmailPattern() 获取
     */
    public func requestPasswordRecovery(): Bool {
        let client = getMTProtoClient()
        let req = AuthRequestPasswordRecovery()
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            notifyError(Int32(errorCode), errorMessage)
            return false
        }
        let resp = AuthPasswordRecoveryResponse.deserialize(data)
        this.recoveryEmailPattern = resp.emailPattern
        this.state = RealAuthState.WaitingPasswordRecovery
        match (this.callback) {
            case Some(cb) =>
                cb.onPasswordRecoveryEmailSent(resp.emailPattern)
                cb.onAuthStateChanged(RealAuthState.WaitingPasswordRecovery)
            case None => ()
        }
        return resp.emailPattern.size > 0
    }

    /**
     * auth.recoverPassword — 用恢复码重置 2FA 密码（用户未登录时）
     */
    public func recoverPassword(code: String): Bool {
        this.lastErrorMessage = ""
        this.lastErrorCode = 0
        let client = getMTProtoClient()
        let req = AuthRecoverPassword()
        req.code = code
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            notifyError(500, "No response from auth.recoverPassword")
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            notifyError(Int32(errorCode), errorMessage)
            return false
        }
        let authResp = AuthAuthorizationResponse.deserialize(data)
        match (authResp.user) {
            case Some(user) =>
                this.currentUser = Some(user)
                this.state = RealAuthState.Authorized
                saveAuthData(user)
                match (this.callback) {
                    case Some(cb) =>
                        cb.onAuthorized(user)
                        cb.onAuthStateChanged(RealAuthState.Authorized)
                    case None => ()
                }
                return true
            case None => return false
        }
    }

    // ==================== TelegramEngine.AccountData: Change Phone, Profile, Push, ToS ====================

    /**
     * 更改手机号 - 发送验证码
     * account.sendChangePhoneCode
     * @return AuthSentCodeResponse，phoneCodeHash 用于 confirmChangePhone
     */
    public func changePhoneNumber(phoneNumber: String): AuthSentCodeResponse {
        let client = getMTProtoClient()
        let req = AccountSendChangePhoneCode()
        req.phoneNumber = phoneNumber
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return AuthSentCodeResponse()
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            let _ = d.readInt32()
            this.lastErrorMessage = d.readString()
            return AuthSentCodeResponse()
        }
        return AuthSentCodeResponse.deserialize(data)
    }

    /**
     * 更改手机号 - 确认验证码
     * account.changePhone
     * @return true 成功，会更新 currentUser 和 AuthStorage
     */
    public func confirmChangePhone(phoneNumber: String, phoneCodeHash: String, code: String): Bool {
        let client = getMTProtoClient()
        let req = AccountChangePhone()
        req.phoneNumber = phoneNumber
        req.phoneCodeHash = phoneCodeHash
        req.phoneCode = code
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            let _ = d.readInt32()
            this.lastErrorMessage = d.readString()
            return false
        }
        let user = UserResponse.deserializeWithConstructor(ctor, d)
        this.currentUser = Some(user)
        let storage = getAuthStorage()
        match (storage.getUserData()) {
            case Some(userData) =>
                userData.phone = phoneNumber
                storage.saveUserData(userData)
            case None => ()
        }
        return true
    }

    /**
     * 更新账号资料（姓名、bio）
     * account.updateProfile
     */
    public func updateAccountInfo(firstName: String, lastName: String, about: String): Bool {
        let client = getMTProtoClient()
        let req = AccountUpdateProfile()
        req.firstName = Some(firstName)
        req.lastName = Some(lastName)
        req.about = if (about.size > 0) { Some(about) } else { None }
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return false
        }
        return true
    }

    /**
     * 注册推送 Token
     * account.registerDevice
     * @param token 设备 token 字符串（hex 或原始）
     * @param tokenType 1=APNS, 2=FCM, 9=APNS VoIP, 13=Huawei
     * @param appSandbox 是否沙盒环境
     */
    public func registerPushToken(token: String, tokenType: Int32, appSandbox: Bool): Bool {
        let client = getMTProtoClient()
        let req = AccountRegisterDevice()
        req.token = token
        req.tokenType = tokenType
        req.appSandbox = appSandbox
        req.secret = Array<Byte>(0, repeat: 0)
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return false
        }
        return ctor == TLConstructors.BOOL_TRUE
    }

    /**
     * 注销推送 Token
     * account.unregisterDevice
     */
    public func unregisterPushToken(token: String, tokenType: Int32): Bool {
        let client = getMTProtoClient()
        let req = AccountUnregisterDevice()
        req.token = token
        req.tokenType = tokenType
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return false
        }
        return ctor == TLConstructors.BOOL_TRUE
    }

    /**
     * 获取服务条款更新
     * help.getTermsOfServiceUpdate
     */
    public func getTermsOfService(): HelpTermsOfServiceUpdateResponse {
        let client = getMTProtoClient()
        let req = HelpGetTermsOfServiceUpdate()
        let data = client.sendRequest(req.toBytes())
        return HelpTermsOfServiceUpdateResponse.deserialize(data)
    }

    /**
     * 接受服务条款
     * help.acceptTermsOfService
     * @param termsId 从 getTermsOfService() 返回的 termsId（DataJSON 字符串）
     */
    public func acceptTermsOfService(termsId: String): Bool {
        let client = getMTProtoClient()
        let req = HelpAcceptTermsOfService()
        req.termsId = termsId
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return false
        }
        return ctor == TLConstructors.BOOL_TRUE
    }

    // ==================== Settings: account TTL (auto-delete) ====================

    /**
     * 获取账号自毁天数（不活跃后自动删除账号）
     * account.getAccountTTL → account.daysTTL
     * 返回 0 表示禁用
     */
    public func getAccountTTL(): Int32 {
        let client = getMTProtoClient()
        let req = AccountGetAccountTTL()
        let data = client.sendRequest(req.toBytes())
        if (data.size < 8) {
            return 0
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return 0
        }
        if (ctor == 0xb8d0afdf) {
            return d.readInt32()
        }
        return 0
    }

    /**
     * 设置账号自毁天数
     * @param days 天数，0 表示禁用
     */
    public func setAccountTTL(days: Int32): Bool {
        let client = getMTProtoClient()
        let req = AccountSetAccountTTL()
        req.days = days
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return false
        }
        return ctor == 0x997275b5
    }

    // ==================== 内部方法 ====================

    private func saveAuthData(user: UserResponse) {
        let storage = getAuthStorage()
        storage.saveAuthState(3) // Authorized

        let userData = StoredUserData()
        userData.id = user.id
        userData.firstName = user.firstName
        userData.lastName = user.lastName
        userData.username = user.username
        userData.phone = user.phone
        userData.isPremium = user.isPremium
        storage.saveUserData(userData)

        // 保存会话数据
        let client = getMTProtoClient()
        let session = client.getCurrentSession()
        let sessionExport = SessionManager.exportSessionData(session)
        let storedSession = StoredSessionData()
        storedSession.dcId = sessionExport.dcId
        match (sessionExport.authKey) {
            case Some(ak) => storedSession.authKey = ak
            case None => ()
        }
        match (sessionExport.authKeyId) {
            case Some(akId) => storedSession.authKeyId = akId
            case None => ()
        }
        match (sessionExport.serverSalt) {
            case Some(ss) => storedSession.serverSalt = ss
            case None => ()
        }
        storedSession.authKeyState = sessionExport.authKeyState
        storage.saveSessionData(storedSession)
    }

    /**
     * 终止指定会话（account.resetAuthorization）
     */
    public func resetAuthorization(hash: Int64): Bool {
        Hilog.info(0, "CjTelegram", "[RealAuthService] resetAuthorization hash=${hash}...")
        let client = getMTProtoClient()
        let req = AccountResetAuthorization()
        req.hash = hash
        let data = client.sendRequest(req.toBytes())
        if (data.size < 4) {
            return false
        }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            return false
        }
        return ctor == 0x997275b5
    }

    /**
     * 删除账号（account.deleteAccount）
     * @param reason 删除原因，可为空
     * @param withPassword 若 true 且账号有 2FA，需传入正确密码；若 false，将触发 7 天延迟删除
     * @return (success, waitSeconds) - 成功时 waitSeconds=0；若返回 2FA_CONFIRM_WAIT_X 则 waitSeconds>0
     */
    public func deleteAccount(reason: String, withPassword: Bool, password: String): (Bool, Int32) {
        Hilog.info(0, "CjTelegram", "[RealAuthService] deleteAccount reason=${reason} withPassword=${withPassword}...")
        this.lastErrorMessage = ""
        this.lastErrorCode = 0
        this.accountResetWaitSeconds = 0

        let client = getMTProtoClient()
        let req = AccountDeleteAccount()
        req.reason = reason
        if (withPassword && password.size > 0) {
            let srp = this.computeCurrentPasswordSRP(password)
            if (srp.srpA.size > 0) {
                req.hasPassword = true
                req.password = srp
            }
        }
        let data = client.sendRequest(req.toBytes())

        if (data.size == 0) {
            notifyError(500, "No response from account.deleteAccount")
            return (false, 0)
        }

        let checkD = TLDeserializer(data)
        let checkCtor = checkD.readUInt32()
        if (checkCtor == TLConstructors.RPC_ERROR || checkCtor == 0x2144ca19) {
            let errorCode = checkD.readInt32()
            let errorMessage = checkD.readString()
            Hilog.info(0, "CjTelegram", "[RealAuthService] deleteAccount error: ${errorCode} ${errorMessage}")
            this.lastErrorCode = Int32(errorCode)
            this.lastErrorMessage = errorMessage
            match (this.callback) {
                case Some(cb) => cb.onError(Int32(errorCode), errorMessage)
                case None => ()
            }
            if (errorMessage.startsWith("2FA_CONFIRM_WAIT_")) {
                let parts = errorMessage.split("_")
                if (parts.size >= 4) {
                    let secStr = parts[3]
                    var sec: Int32 = 0
                    for (ch in secStr) {
                        let code = UInt32(ch)
                        if (code >= 48 && code <= 57) {
                            sec = sec * 10 + Int32(code - 48)
                        }
                    }
                    this.accountResetWaitSeconds = sec
                    this.state = RealAuthState.AwaitingAccountReset
                    match (this.callback) {
                        case Some(cb) => cb.onAuthStateChanged(RealAuthState.AwaitingAccountReset)
                        case None => ()
                    }
                    return (false, sec)
                }
            }
            return (false, 0)
        }

        if (checkCtor == 0x997275b5) {
            this.state = RealAuthState.Unauthorized
            this.currentUser = None
            this.phoneCodeHash = ""
            let storage = getAuthStorage()
            storage.clearAll()
            SessionManager.clearAllSessions()
            match (this.callback) {
                case Some(cb) => cb.onAuthStateChanged(RealAuthState.Unauthorized)
                case None => ()
            }
            Hilog.info(0, "CjTelegram", "[RealAuthService] Account deleted successfully")
            return (true, 0)
        }
        return (false, 0)
    }

    private func notifyError(code: Int32, message: String) {
        Hilog.info(0, "CjTelegram", "[RealAuthService] Error ${code}: ${message}")
        this.lastErrorCode = code
        this.lastErrorMessage = message
        match (this.callback) {
            case Some(cb) => cb.onError(code, message)
            case None => ()
        }
    }
}

func extractDCId(errorMessage: String): Int64 {
    // 从 "PHONE_MIGRATE_2" 提取 2
    let parts = errorMessage.split("_")
    if (parts.size > 0) {
        let lastPart = parts[parts.size - 1]
        // 尝试解析数字
        var result: Int64 = 0
        for (ch in lastPart) {
            let code = UInt32(ch)
            if (code >= 48 && code <= 57) {
                result = result * 10 + Int64(code - 48)
            }
        }
        if (result > 0) {
            return result
        }
    }
    return 2 // 默认 DC2
}
