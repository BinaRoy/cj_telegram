package ohos_app_cangjie_entry.core.mtproto

import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import std.collection.HashMap
import std.net.TcpSocket
import std.sync.ReentrantMutex
/**
 * 传输状态
 */
public enum TransportState {
    | Disconnected
    | Connecting
    | Connected
    | Error_

    public func ordinal(): Int32 {
        match (this) {
            case Disconnected => 0
            case Connecting => 1
            case Connected => 2
            case Error_ => 3
        }
    }

    public operator func ==(right: TransportState): Bool {
        return this.ordinal() == right.ordinal()
    }

    public operator func !=(right: TransportState): Bool {
        return this.ordinal() != right.ordinal()
    }
}

/**
 * 传输回调接口
 * 
 * 对应 TelegramHarmony 的 MTProtoTransport.ets TransportCallback
 */
public interface TransportCallback {
    func onConnected(): Unit
    func onDisconnected(): Unit
    func onData(data: Array<Byte>): Unit
    func onError(error: String): Unit
}

/**
 * TCP 传输类（Abridged 协议）
 * 
 * 对应 TelegramHarmony 的 MTProtoTransport.ets TCPTransport
 * 使用 Cangjie 标准库 std.net.TcpSocket
 */
public class TCPTransport {
    private var tcpSocket: Option<TcpSocket> = None
    private let dc: DataCenter
    private var state: TransportState = TransportState.Disconnected
    private var callback: Option<TransportCallback> = None
    private var receiveBuffer: Array<Byte> = Array<Byte>(0, repeat: 0)
    private let mutex = ReentrantMutex()
    private var running: Bool = false
    private var _consecutiveReadErrors: Int64 = 0

    public init(dc: DataCenter) {
        this.dc = dc
    }

    public func setCallback(callback: TransportCallback) {
        this.callback = Some(callback)
    }

    public func getState(): TransportState {
        return this.state
    }

    public func isConnected(): Bool {
        return this.state == TransportState.Connected
    }

    /**
     * 连接到服务器
     */
    public func connect() {
        if (this.state == TransportState.Connecting || this.state == TransportState.Connected) {
            return
        }

        this.state = TransportState.Connecting
        Hilog.info(0, "CjTelegram", "[Transport] Connecting to DC${this.dc.id}: ${this.dc.host}:${this.dc.port}")

        try {
            let sock = TcpSocket(this.dc.host, this.dc.port)
            sock.connect()
            this.tcpSocket = Some(sock)
            this.state = TransportState.Connected
            Hilog.info(0, "CjTelegram", "[Transport] Connected to DC${this.dc.id} successfully!")

            // 发送 Abridged 协议标识 (0xef)
            let abridgedId = Array<Byte>(1, repeat: 0)
            abridgedId[0] = UInt8(0xEFu8)
            sock.write(abridgedId)
            Hilog.info(0, "CjTelegram", "[Transport] Abridged identifier sent")

            this.running = true

            match (this.callback) {
                case Some(cb) => cb.onConnected()
                case None => ()
            }

            // 启动接收循环（由调用者在 spawn 中调用 startReceiveLoop）
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[Transport] Connection failed: ${e}")
            this.state = TransportState.Error_
            match (this.callback) {
                case Some(cb) => cb.onError("Connection failed: ${e}")
                case None => ()
            }
        }
    }

    /**
     * 启动接收循环（在 spawn 中调用）
     * 
     * 关键修复：将 socket I/O 错误与消息处理错误分离
     * - socket 错误 → 退出循环（连接已断）
     * - 消息处理错误 → 日志记录但继续循环（不丢失后续消息）
     */
    public func startReceiveLoop() {
        let buf = Array<Byte>(8192, repeat: 0)
        while (this.running) {
            match (this.tcpSocket) {
                case Some(sock) =>
                    // Step 1: 读取 socket 数据（I/O 层）
                    var bytesRead: Int64 = 0
                    var readError = false
                    try {
                        bytesRead = sock.read(buf)
                    } catch (e: Exception) {
                        if (this.running) {
                            Hilog.info(0, "CjTelegram", "[Transport] Socket read error, will retry")
                            // 不立即退出 — 可能是临时超时
                            // 等待短暂时间后重试
                            readError = true
                        }
                    }

                    if (readError) {
                        // 检查 socket 是否仍然有效
                        if (!this.running) { break }
                        // 计数连续错误，超过阈值则退出
                        _consecutiveReadErrors += 1
                        if (_consecutiveReadErrors > 30) {
                            Hilog.info(0, "CjTelegram", "[Transport] Too many consecutive read errors, exiting loop")
                            this.running = false
                            this.state = TransportState.Error_
                            match (this.callback) {
                                case Some(cb) => cb.onError("Too many read errors")
                                case None => ()
                            }
                            break
                        }
                        continue
                    }
                    // 读取成功，重置连续错误计数
                    _consecutiveReadErrors = 0

                    if (bytesRead > 0) {
                        let newData = ByteUtils.slice(buf, 0, bytesRead)
                        mutex.lock()
                        this.receiveBuffer = ByteUtils.concat2(this.receiveBuffer, newData)
                        mutex.unlock()

                        // Step 2: 处理缓冲区（消息处理层）
                        // 单独 try-catch — 处理错误不杀循环!
                        try {
                            processBuffer()
                        } catch (_e: Exception) {
                            Hilog.info(0, "CjTelegram", "[Transport] processBuffer error, continuing receive loop")
                            // 清理可能损坏的缓冲区
                            mutex.lock()
                            this.receiveBuffer = Array<Byte>(0, repeat: 0)
                            mutex.unlock()
                        }
                    } else if (bytesRead == 0) {
                        // 连接被远端关闭
                        this.running = false
                        this.state = TransportState.Disconnected
                        match (this.callback) {
                            case Some(cb) => cb.onDisconnected()
                            case None => ()
                        }
                    }
                case None =>
                    this.running = false
            }
        }
    }

    /**
     * 断开连接
     */
    public func disconnect() {
        this.running = false
        match (this.tcpSocket) {
            case Some(sock) =>
                try {
                    sock.close()
                } catch (_e: Exception) {
                    // 忽略关闭错误
                }
                this.tcpSocket = None
            case None => ()
        }
        this.state = TransportState.Disconnected
        this.receiveBuffer = Array<Byte>(0, repeat: 0)
    }

    /**
     * 发送数据（Abridged 格式封装）
     */
    public func send(data: Array<Byte>) {
        if (this.state != TransportState.Connected) {
            return
        }

        let packet = wrapAbridged(data)
        match (this.tcpSocket) {
            case Some(sock) =>
                try {
                    sock.write(packet)
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[Transport] Send failed: ${e}")
                    this.state = TransportState.Disconnected
                }
            case None => ()
        }
    }

    /**
     * Abridged 格式封装
     * 
     * 如果 length/4 < 127: 1字节长度头
     * 如果 length/4 >= 127: 4字节长度头（0x7F + 3字节长度）
     */
    private func wrapAbridged(data: Array<Byte>): Array<Byte> {
        let length = data.size / 4

        if (length < 127) {
            let result = Array<Byte>(1 + data.size, repeat: 0)
            result[0] = UInt8(length)
            ByteUtils.copyTo(data, result, 1)
            return result
        } else {
            let result = Array<Byte>(4 + data.size, repeat: 0)
            result[0] = 127
            result[1] = UInt8(length & 0xFF)
            result[2] = UInt8((length >> 8) & 0xFF)
            result[3] = UInt8((length >> 16) & 0xFF)
            ByteUtils.copyTo(data, result, 4)
            return result
        }
    }

    /**
     * 处理接收缓冲区
     * 
     * 关键修复：每个消息的处理独立 try-catch
     * 一条消息解析失败不影响后续消息的接收
     */
    private func processBuffer() {
        while (true) {
            mutex.lock()
            let bufLen = this.receiveBuffer.size
            mutex.unlock()

            if (bufLen == 0) {
                break
            }

            let parsed = tryParseAbridged()
            match (parsed) {
                case Some(data) =>
                    match (this.callback) {
                        case Some(cb) =>
                            // 每条消息独立 try-catch — 保护接收循环
                            try {
                                cb.onData(data)
                            } catch (_e: Exception) {
                                Hilog.info(0, "CjTelegram", "[Transport] Message processing error, skipping message")
                            }
                        case None => ()
                    }
                case None => break  // 数据不完整
            }
        }
    }

    /**
     * 尝试解析 Abridged 格式的消息
     */
    private func tryParseAbridged(): Option<Array<Byte>> {
        mutex.lock()
        if (this.receiveBuffer.size < 1) {
            mutex.unlock()
            return None
        }

        let firstByte = UInt8(this.receiveBuffer[0])

        // Quick ACK (最高位为 1)
        if ((firstByte & 0x80) != 0) {
            if (this.receiveBuffer.size < 4) {
                mutex.unlock()
                return None
            }
            // 跳过 4 字节 Quick ACK
            this.receiveBuffer = ByteUtils.slice(this.receiveBuffer, 4, this.receiveBuffer.size)
            mutex.unlock()
            return None
        }

        var headerLength: Int64 = 0
        var dataLength: Int64 = 0

        if (Int64(firstByte) < 127) {
            headerLength = 1
            dataLength = Int64(firstByte) * 4
        } else if (Int64(firstByte) == 127) {
            if (this.receiveBuffer.size < 4) {
                mutex.unlock()
                return None
            }
            headerLength = 4
            let b1 = Int64(UInt8(this.receiveBuffer[1]))
            let b2 = Int64(UInt8(this.receiveBuffer[2]))
            let b3 = Int64(UInt8(this.receiveBuffer[3]))
            dataLength = (b1 | (b2 << 8) | (b3 << 16)) * 4
        } else {
            // 不应到达
            this.receiveBuffer = Array<Byte>(0, repeat: 0)
            mutex.unlock()
            return None
        }

        let totalLength = headerLength + dataLength
        if (this.receiveBuffer.size < totalLength) {
            mutex.unlock()
            return None
        }

        let data = ByteUtils.slice(this.receiveBuffer, headerLength, totalLength)
        this.receiveBuffer = ByteUtils.slice(this.receiveBuffer, totalLength, this.receiveBuffer.size)
        mutex.unlock()

        return Some(data)
    }
}

/**
 * 传输管理器 - 管理多个数据中心的连接
 * 
 * 对应 TelegramHarmony 的 MTProtoTransport.ets TransportManager
 */
public class TransportManager {
    private var transports = HashMap<Int64, TCPTransport>()

    public func getTransport(dcId: Int64): TCPTransport {
        if (transports.contains(dcId)) {
            return transports[dcId]
        }
        let dc = match (MTProtoConfig.getDCById(dcId)) {
            case Some(d) => d
            case None => MTProtoConfig.getDefaultDC()
        }
        let transport = TCPTransport(dc)
        transports[dcId] = transport
        return transport
    }

    public func disconnectAll() {
        for ((_, transport) in transports) {
            transport.disconnect()
        }
        transports = HashMap<Int64, TCPTransport>()
    }
}
