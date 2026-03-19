package ohos_app_cangjie_entry.core.mtproto

import kit.PerformanceAnalysisKit.Hilog
import std.collection.HashMap
import std.sync.ReentrantMutex
internal import std.time.*
/**
 * RPC 回调
 */
public class RPCCallback {
    public var resolve: Option<(Array<Byte>) -> Unit> = None
    public var reject: Option<(String) -> Unit> = None
    public var timestamp: Int64 = 0
}

/**
 * MTProto 客户端
 * 
 * 对应 TelegramHarmony 的 MTProtoClient.ets
 * 管理与 Telegram 服务器的通信：
 * - 认证密钥创建（DH 交换）
 * - 消息加密/解密
 * - RPC 请求/响应关联
 * - DC 迁移
 */
public class MTProtoClient <: TransportCallback {
    private var transportManager: TransportManager = TransportManager()
    private var session: SessionInfo
    private var pendingRPCs: HashMap<String, RPCCallback> = HashMap<String, RPCCallback>()
    private var timeOffset: Int64 = 0
    private var updateCallback: Option<(Array<Byte>) -> Unit> = None
    private var connectionInitialized: Bool = false
    private let rpcMutex = ReentrantMutex()

    // 响应缓冲（同步等待用）
    private var syncResponseData: Option<Array<Byte>> = None
    private var syncResponseMsgId: String = ""
    private let syncMutex = ReentrantMutex()
    // 请求互斥锁：防止多个线程同时调用 sendRPCRequest
    // 因为 syncResponseMsgId 只有一个槽位，并发调用会互相覆盖导致响应丢失
    private let requestMutex = ReentrantMutex()

    public init(specificDcId!: Int64 = -1) {
        let dcId = if (specificDcId >= 0) { specificDcId } else {
            if (MTProtoConfig.USE_TEST_DC) { 2 } else { 1 }
        }
        this.session = SessionManager.getSession(dcId)
    }

    public func setUpdateCallback(callback: (Array<Byte>) -> Unit) {
        this.updateCallback = Some(callback)
    }

    public func hasAuthKey(): Bool {
        match (this.session.authKey) {
            case Some(key) => return key.size > 0
            case None => return false
        }
    }

    public func getCurrentDcId(): Int64 {
        return this.session.dcId
    }

    public func isTransportConnected(): Bool {
        let transport = this.transportManager.getTransport(this.session.dcId)
        return transport.isConnected()
    }

    public func getCurrentSession(): SessionInfo {
        return this.session
    }

    /**
     * 初始化客户端（阻塞，应在 spawn 中调用）
     */
    public func initialize(forceNewAuthKey!: Bool = false, specificDcId!: Int64 = -1) {
        let dcId = if (specificDcId >= 0) { specificDcId } else {
            if (MTProtoConfig.USE_TEST_DC) { 2 } else { 1 }
        }
        this.session = SessionManager.getSession(dcId)

        Hilog.info(0, "CjTelegram", "[MTProtoClient] Initializing DC${dcId}...")

        if (forceNewAuthKey) {
            match (this.session.authKey) {
                case Some(_) =>
                    this.session.authKey = None
                    this.session.authKeyId = None
                    this.session.serverSalt = None
                    this.session.authKeyState = AuthKeyState.None_
                    this.session.generateSessionId()
                    this.session.seqNo = 0
                    SessionManager.saveSession(this.session)
                case None => ()
            }
        }

        // 连接到服务器
        let transport = this.transportManager.getTransport(dcId)
        transport.setCallback(this)

        if (!transport.isConnected()) {
            transport.connect()
            // 启动接收循环（在 spawn 中）
            let transportRef = transport
            spawn {
                transportRef.startReceiveLoop()
            }
        }

        // 如果没有认证密钥，创建一个
        if (!hasAuthKey()) {
            Hilog.info(0, "CjTelegram", "[MTProtoClient] No auth key found, creating...")
            createAuthKey()
            Hilog.info(0, "CjTelegram", "[MTProtoClient] Auth key creation completed")
        }

        Hilog.info(0, "CjTelegram", "[MTProtoClient] Initialization COMPLETE")
    }

    /**
     * 创建认证密钥
     */
    private func createAuthKey() {
        let dcId = this.session.dcId
        let transport = this.transportManager.getTransport(dcId)

        let authKeyCreator = AuthKeyCreator(transport)
        let result = authKeyCreator.createAuthKey()

        if (result.authKey.size == 0) {
            Hilog.info(0, "CjTelegram", "[MTProtoClient] Auth key creation failed!")
            return
        }

        this.session.authKey = Some(result.authKey)
        this.session.authKeyId = Some(result.authKeyId)
        this.session.serverSalt = Some(result.serverSalt)
        this.timeOffset = result.timeOffset

        this.session.generateSessionId()
        this.session.seqNo = 0
        this.session.authKeyState = AuthKeyState.Created
        SessionManager.saveSession(this.session)

        // 恢复回调到 MTProtoClient
        transport.setCallback(this)

        Hilog.info(0, "CjTelegram", "[MTProtoClient] Auth key created. ID: ${ByteUtils.toHex(result.authKeyId)}")
    }

    /**
     * 发送 RPC 请求（公开接口）
     * 自动处理 initConnection/invokeWithLayer 包装
     * 对应 TelegramHarmony MTProtoClient.sendRequest
     */
    public func sendRequest(data: Array<Byte>): Array<Byte> {
        // 确保连接已初始化（第一次请求自动发送 invokeWithLayer + initConnection）
        if (!this.connectionInitialized) {
            initConnectionLayer()
        }

        return sendRPCRequest(data)
    }

    /**
     * 初始化连接：发送 invokeWithLayer(initConnection(help.getConfig))
     * 对应 TelegramHarmony MTProtoClient.initConnection
     * 
     * Telegram 协议要求每个新连接的第一个请求必须用 invokeWithLayer + initConnection 包装
     */
    private func initConnectionLayer() {
        Hilog.info(0, "CjTelegram", "[MTProtoClient] Initializing connection with Layer ${MTProtoConfig.LAYER}...")

        // 1. 内层: help.getConfig
        let getConfig = HelpGetConfig()
        let getConfigBytes = getConfig.toBytes()

        // 2. 中层: initConnection 包裹 help.getConfig
        let initConn = InitConnection()
        initConn.query = getConfigBytes
        let initConnBytes = initConn.toBytes()

        // 3. 外层: invokeWithLayer 包裹 initConnection
        let invokeLayer = InvokeWithLayer()
        invokeLayer.query = initConnBytes
        let requestBytes = invokeLayer.toBytes()

        Hilog.info(0, "CjTelegram", "[MTProtoClient] Sending invokeWithLayer+initConnection+help.getConfig...")

        try {
            let _ = sendRPCRequest(requestBytes)
            this.connectionInitialized = true
            Hilog.info(0, "CjTelegram", "[MTProtoClient] Connection initialized successfully")
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[MTProtoClient] Init connection failed: ${e}, marking as initialized anyway")
            // 忽略错误，继续发送请求（与 TelegramHarmony 行为一致）
            this.connectionInitialized = true
        }
    }

    /**
     * 发送 RPC 请求（内部实现，阻塞等待响应）
     */
    private func sendRPCRequest(data: Array<Byte>): Array<Byte> {
        // 请求互斥：同一时刻只能有一个 RPC 请求在等待响应
        // 防止 syncResponseMsgId 被并发覆盖导致响应丢失
        requestMutex.lock()
        var result = Array<Byte>(0, repeat: 0)
        try {
            result = sendRPCRequestLocked(data)
        } catch (_e: Exception) {
            Hilog.info(0, "CjTelegram", "[MTProtoClient] sendRPCRequest exception")
        }
        requestMutex.unlock()
        return result
    }

    private func sendRPCRequestLocked(data: Array<Byte>): Array<Byte> {
        if (!hasAuthKey()) {
            Hilog.info(0, "CjTelegram", "[MTProtoClient] Auth key not available!")
            return Array<Byte>(0, repeat: 0)
        }

        let msgId = this.session.generateMessageId()
        let seqNo = this.session.getNextSeqNo(true)

        // 构建消息
        let message = buildMessage(msgId, seqNo, data)

        // 加密消息
        let encrypted = encryptMessage(message)

        // 发送
        let dcId = this.session.dcId
        let transport = this.transportManager.getTransport(dcId)

        if (!transport.isConnected()) {
            transport.connect()
            transport.setCallback(this)
            let transportRef = transport
            spawn {
                transportRef.startReceiveLoop()
            }
        }

        // 设置同步等待
        let msgIdStr = "${msgId}"
        syncMutex.lock()
        this.syncResponseData = None
        this.syncResponseMsgId = msgIdStr
        syncMutex.unlock()

        // 注册 pending RPC
        let callback = RPCCallback()
        callback.timestamp = DateTime.now().toUnixTimeStamp().toMilliseconds()
        rpcMutex.lock()
        this.pendingRPCs[msgIdStr] = callback
        rpcMutex.unlock()

        // 发送
        transport.send(encrypted)

        // 阻塞等待响应
        var waited: Int64 = 0
        let maxWait = MTProtoConfig.REQUEST_TIMEOUT
        while (waited < maxWait) {
            syncMutex.lock()
            let hasResponse = !this.syncResponseData.isNone()
            syncMutex.unlock()

            if (hasResponse) {
                break
            }

            unsafe {
                let _ = LibC.usleep(10000)  // 10ms
            }
            waited += 10
        }

        // 清理 pending RPC
        rpcMutex.lock()
        let _ = this.pendingRPCs.remove(msgIdStr)
        rpcMutex.unlock()

        syncMutex.lock()
        let result = match (this.syncResponseData) {
            case Some(r) => r
            case None =>
                Hilog.info(0, "CjTelegram", "[MTProtoClient] Request timeout!")
                Array<Byte>(0, repeat: 0)
        }
        this.syncResponseData = None
        syncMutex.unlock()

        return result
    }

    /**
     * 构建消息
     */
    private func buildMessage(msgId: Int64, seqNo: Int32, data: Array<Byte>): Array<Byte> {
        let serializer = TLSerializer()

        // server_salt (8 bytes)
        match (this.session.serverSalt) {
            case Some(salt) where salt.size == 8 =>
                serializer.writeRawBytes(salt)
            case _ =>
                serializer.writeInt64(0)
        }

        // session_id (8 bytes)
        match (this.session.sessionId) {
            case Some(sid) where sid.size == 8 =>
                serializer.writeRawBytes(sid)
            case _ =>
                this.session.generateSessionId()
                match (this.session.sessionId) {
                    case Some(sid) => serializer.writeRawBytes(sid)
                    case None => serializer.writeInt64(0)
                }
        }

        // message_id, seq_no, message_data_length, message_data
        serializer.writeInt64(msgId)
        serializer.writeInt32(seqNo)
        serializer.writeInt32(Int32(data.size))
        serializer.writeRawBytes(data)

        return serializer.getBytes()
    }

    /**
     * 加密消息
     */
    private func encryptMessage(data: Array<Byte>): Array<Byte> {
        let authKey = match (this.session.authKey) {
            case Some(ak) => ak
            case None => return data
        }
        let authKeyId = match (this.session.authKeyId) {
            case Some(akId) => akId
            case None => return data
        }

        let encrypted = MTProtoCrypto.encryptMessage(authKey, authKeyId, data, true)
        return encrypted.toBytes()
    }

    /**
     * 解密消息
     */
    private func decryptMessage(data: Array<Byte>): Array<Byte> {
        let authKey = match (this.session.authKey) {
            case Some(ak) => ak
            case None => return data
        }

        if (data.size < 24) {
            return data
        }

        let msgKey = ByteUtils.slice(data, 8, 24)
        let encryptedData = ByteUtils.slice(data, 24, data.size)

        return MTProtoCrypto.decryptMessage(authKey, msgKey, encryptedData, false)
    }

    // ============ TransportCallback 实现 ============

    public open func onConnected(): Unit {
        Hilog.info(0, "CjTelegram", "[MTProtoClient] Transport connected")
    }

    public open func onDisconnected(): Unit {
        Hilog.info(0, "CjTelegram", "[MTProtoClient] Transport disconnected")
        this.connectionInitialized = false
    }

    public open func onData(data: Array<Byte>): Unit {
        handleIncomingData(data)
    }

    public open func onError(error: String): Unit {
        Hilog.info(0, "CjTelegram", "[MTProtoClient] Transport error: ${error}")
    }

    /**
     * 处理接收到的数据
     */
    private func handleIncomingData(data: Array<Byte>) {
        if (data.size < 8) {
            if (data.size == 4) {
                let errorCode = ByteUtils.bytesToInt32(data)
                Hilog.info(0, "CjTelegram", "[MTProtoClient] Transport error code: ${errorCode}")
                if (errorCode == -404) {
                    // Auth key not found on server
                    this.session.authKey = None
                    this.session.authKeyId = None
                    this.session.serverSalt = None
                    this.session.authKeyState = AuthKeyState.None_
                    this.connectionInitialized = false
                    SessionManager.saveSession(this.session)
                }
            }
            return
        }

        // 检查是否是未加密消息
        let authKeyId = ByteUtils.slice(data, 0, 8)
        if (ByteUtils.isZero(authKeyId)) {
            // 未加密消息（密钥交换阶段）
            return
        }

        // 检查 auth key
        match (this.session.authKeyId) {
            case Some(localAkId) =>
                if (!ByteUtils.equals(authKeyId, localAkId)) {
                    Hilog.info(0, "CjTelegram", "[MTProtoClient] auth_key_id mismatch, ignoring")
                    return
                }
            case None =>
                return
        }

        // 解密消息
        let decrypted = decryptMessage(data)
        handleDecryptedMessage(decrypted)
    }

    /**
     * 处理解密后的消息
     */
    private func handleDecryptedMessage(data: Array<Byte>) {
        // 跳过 server_salt(8) + session_id(8) = 16
        if (data.size < 24) {
            return
        }
        let deserializer = TLDeserializer(ByteUtils.slice(data, 16, data.size))
        let msgId = deserializer.readInt64()
        let _ = deserializer.readInt32()  // seqNo
        let length = deserializer.readInt32()
        let messageData = deserializer.readRawBytes(Int64(length))
        processMessage(msgId, messageData)
    }

    /**
     * 处理消息
     */
    private func processMessage(msgId: Int64, data: Array<Byte>): Unit {
        if (data.size < 4) {
            return
        }
        let deserializer = TLDeserializer(data)
        let constructor = deserializer.readUInt32()

        if (constructor == TLConstructors.RPC_RESULT) {
            handleRPCResult(deserializer)
        } else if (constructor == TLConstructors.MSG_CONTAINER) {
            handleMsgContainer(deserializer)
        } else if (constructor == TLConstructors.GZIP_PACKED) {
            // *** 关键修复：服务器可能将推送更新用 GZIP 压缩 ***
            // 例如 phoneCallAccepted 经常被压缩为 gzip_packed
            // 必须解压后递归处理，否则 updateCallback 收到的是压缩数据
            let compressedData = deserializer.readBytes()
            let decompressed = decompress(compressedData)
            Hilog.info(0, "CjTelegram", "[MTProtoClient] GZIP_PACKED decompressed: ${compressedData.size} -> ${decompressed.size} bytes")
            if (decompressed.size >= 4) {
                processMessage(msgId, decompressed)
            }
        } else if (constructor == TLConstructors.NEW_SESSION_CREATED) {
            handleNewSession(deserializer)
        } else if (constructor == TLConstructors.BAD_SERVER_SALT) {
            handleBadServerSalt(deserializer)
        } else if (constructor == TLConstructors.MSGS_ACK) {
            // 忽略确认消息
        } else if (constructor == TLConstructors.PONG) {
            let pong = Pong.deserialize(deserializer)
            Hilog.info(0, "CjTelegram", "[MTProtoClient] Pong received, pingId: ${pong.pingId}")
        } else {
            // 可能是更新消息
            match (this.updateCallback) {
                case Some(cb) => cb(data)
                case None => ()
            }
        }
    }

    /**
     * 处理 RPC 结果
     */
    private func handleRPCResult(deserializer: TLDeserializer) {
        let reqMsgId = deserializer.readInt64()
        let resultConstructor = deserializer.peekUInt32()
        let msgIdStr = "${reqMsgId}"

        if (resultConstructor == TLConstructors.RPC_ERROR) {
            let _ = deserializer.readUInt32()
            let rpcError = RPCError.deserialize(deserializer)
            Hilog.info(0, "CjTelegram", "[MTProtoClient] RPC Error ${rpcError.errorCode}: ${rpcError.errorMessage}")

            // 将 RPC 错误重新序列化为字节，以便调用者可以解析
            let errorSerializer = TLSerializer()
            errorSerializer.writeUInt32(TLConstructors.RPC_ERROR)
            errorSerializer.writeInt32(rpcError.errorCode)
            errorSerializer.writeString(rpcError.errorMessage)
            let errorBytes = errorSerializer.getBytes()

            // 通知同步等待
            syncMutex.lock()
            if (this.syncResponseMsgId == msgIdStr) {
                this.syncResponseData = Some(errorBytes)
            }
            syncMutex.unlock()
        } else if (resultConstructor == TLConstructors.GZIP_PACKED) {
            let _ = deserializer.readUInt32()
            let compressedData = deserializer.readBytes()
            let decompressedData = decompress(compressedData)

            syncMutex.lock()
            if (this.syncResponseMsgId == msgIdStr) {
                this.syncResponseData = Some(decompressedData)
            }
            syncMutex.unlock()
        } else {
            let remaining = deserializer.remaining()
            let resultData = deserializer.readRawBytes(remaining)

            syncMutex.lock()
            if (this.syncResponseMsgId == msgIdStr) {
                this.syncResponseData = Some(resultData)
            }
            syncMutex.unlock()
        }
    }

    /**
     * 处理消息容器
     */
    private func handleMsgContainer(deserializer: TLDeserializer) {
        let container = MsgContainer.deserialize(deserializer)
        for (msg in container.messages) {
            // 单条消息处理失败不影响容器内其他消息
            try {
                processMessage(msg.msgId, msg.body)
            } catch (_e: Exception) {
                Hilog.info(0, "CjTelegram", "[MTProtoClient] Error processing container msg, skipping")
            }
        }
    }

    /**
     * 处理新会话创建
     */
    private func handleNewSession(deserializer: TLDeserializer) {
        let newSession = NewSessionCreated.deserialize(deserializer)
        this.session.serverSalt = Some(ByteUtils.int64ToBytes(newSession.serverSalt))
        SessionManager.saveSession(this.session)
    }

    /**
     * 处理错误的服务器盐
     */
    private func handleBadServerSalt(deserializer: TLDeserializer) {
        let badSalt = BadServerSaltMsg.deserialize(deserializer)
        Hilog.info(0, "CjTelegram", "[MTProtoClient] Bad server salt, updating...")
        this.session.serverSalt = Some(ByteUtils.int64ToBytes(badSalt.newServerSalt))
        SessionManager.saveSession(this.session)
    }

    /**
     * 确保连接和接收循环都存活
     * 用于 CallService 在轮询间隔中确认连接健康
     */
    public func ensureConnectionAlive(): Unit {
        let dcId = this.session.dcId
        let transport = this.transportManager.getTransport(dcId)
        if (!transport.isConnected()) {
            Hilog.info(0, "CjTelegram", "[MTProtoClient] Connection lost, reconnecting for push updates...")
            transport.connect()
            transport.setCallback(this)
            let transportRef = transport
            spawn {
                transportRef.startReceiveLoop()
            }
        }
    }

    /**
     * 断开连接
     */
    public func disconnect() {
        this.transportManager.disconnectAll()
        this.connectionInitialized = false
    }

    /**
     * 迁移到指定数据中心
     */
    public func migrateToDC(dcId: Int64) {
        Hilog.info(0, "CjTelegram", "[MTProtoClient] Migrating to DC${dcId}...")

        this.transportManager.disconnectAll()
        this.connectionInitialized = false

        this.session = SessionManager.getSession(dcId)
        this.session.authKey = None
        this.session.authKeyId = None
        this.session.serverSalt = None
        this.session.authKeyState = AuthKeyState.None_
        this.session.generateSessionId()
        this.session.seqNo = 0
        SessionManager.saveSession(this.session)

        // 连接到新 DC
        let transport = this.transportManager.getTransport(dcId)
        transport.setCallback(this)
        transport.connect()
        let transportRef = transport
        spawn {
            transportRef.startReceiveLoop()
        }

        // 创建新的 auth key
        createAuthKey()

        Hilog.info(0, "CjTelegram", "[MTProtoClient] Migration to DC${dcId} COMPLETE")
    }
}

// ==================== 全局客户端管理 ====================

private var _globalClient: Option<MTProtoClient> = None
private var _dcClients = HashMap<Int64, MTProtoClient>()
private var _authorizedDCs = HashMap<Int64, Bool>()
private let _dcClientMutex = ReentrantMutex()

/**
 * 获取主客户端的 DC ID（不创建客户端）。
 * 用于 persist callback 判断是否应保存此 session —— 仅持久化主 DC 的 session，
 * 防止辅助 DC 客户端（如 getClientForDC）覆盖主 session。
 */
public func getMainClientDcId(): Int64 {
    match (_globalClient) {
        case Some(client) => return client.getCurrentDcId()
        case None => return -1
    }
}

/**
 * 获取全局 MTProto 客户端实例
 */
public func getMTProtoClient(specificDcId!: Int64 = -1): MTProtoClient {
    match (_globalClient) {
        case Some(client) => return client
        case None =>
            let client = MTProtoClient(specificDcId: specificDcId)
            _globalClient = Some(client)
            return client
    }
}

/**
 * 获取指定 DC 的客户端实例（用于跨 DC 文件下载）
 * 如果 dcId 等于主客户端的 DC，直接返回主客户端。
 * 否则创建新客户端并通过 auth.exportAuthorization / auth.importAuthorization 导入授权。
 */
public func getClientForDC(dcId: Int64): MTProtoClient {
    let mainClient = getMTProtoClient()
    let mainDcId = mainClient.getCurrentDcId()

    if (mainDcId == dcId) {
        return mainClient
    }

    _dcClientMutex.lock()
    let cached = _dcClients.contains(dcId) && _authorizedDCs.contains(dcId)
    if (cached) {
        let client = _dcClients[dcId]
        _dcClientMutex.unlock()
        return client
    }
    _dcClientMutex.unlock()

    Hilog.info(0, "CjTelegram", "[DCRouter] Creating client for DC${dcId}...")

    let exportReq = AuthExportAuthorization()
    exportReq.dcId = Int32(dcId)
    let exportResponse = mainClient.sendRequest(exportReq.toBytes())

    let (exportId, exportBytes) = parseExportedAuthorization(exportResponse)
    if (exportId == 0 && exportBytes.size == 0) {
        Hilog.info(0, "CjTelegram", "[DCRouter] Failed to export authorization for DC${dcId}")
        return mainClient
    }

    Hilog.info(0, "CjTelegram", "[DCRouter] Exported auth: id=${exportId}, bytes=${exportBytes.size}")

    let dcClient = MTProtoClient(specificDcId: dcId)
    dcClient.initialize(specificDcId: dcId)
    Hilog.info(0, "CjTelegram", "[DCRouter] DC${dcId} client initialized, hasAuthKey=${dcClient.hasAuthKey()}")

    let importReq = AuthImportAuthorization()
    importReq.id = exportId
    importReq.bytes = exportBytes
    let importResponse = dcClient.sendRequest(importReq.toBytes())
    Hilog.info(0, "CjTelegram", "[DCRouter] Import auth response: ${importResponse.size} bytes")

    _dcClientMutex.lock()
    _dcClients[dcId] = dcClient
    _authorizedDCs[dcId] = true
    _dcClientMutex.unlock()

    Hilog.info(0, "CjTelegram", "[DCRouter] DC${dcId} client ready")
    return dcClient
}

/**
 * 解析 auth.exportedAuthorization#b434e2b8 响应
 * 返回 (id: Int64, bytes: Array<Byte>)
 */
func parseExportedAuthorization(data: Array<Byte>): (Int64, Array<Byte>) {
    if (data.size < 4) {
        return (0, Array<Byte>(0, repeat: 0))
    }
    let d = TLDeserializer(data)
    let constructor = d.readUInt32()
    if (constructor == 0xb434e2b8) {
        let id = d.readInt64()
        let bytes = d.readBytes()
        return (id, bytes)
    }
    if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
        let errorCode = d.readInt32()
        let errorMessage = d.readString()
        Hilog.info(0, "CjTelegram", "[DCRouter] Export auth error: ${errorCode} ${errorMessage}")
    }
    return (0, Array<Byte>(0, repeat: 0))
}

/**
 * 重置全局客户端
 */
public func resetGlobalClient() {
    match (_globalClient) {
        case Some(client) =>
            client.disconnect()
            _globalClient = None
        case None => ()
    }
    _dcClientMutex.lock()
    for ((_, client) in _dcClients) {
        client.disconnect()
    }
    _dcClients = HashMap<Int64, MTProtoClient>()
    _authorizedDCs = HashMap<Int64, Bool>()
    _dcClientMutex.unlock()
}
