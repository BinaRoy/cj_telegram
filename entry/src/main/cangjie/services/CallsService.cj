package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.{getMTProtoClient, TLDeserializer, TLObject, InputPeerChannel, InputPeerChat, PhoneGetGroupCall, PhoneCreateGroupCall, PhoneGetGroupParticipants, PhoneLeaveGroupCall, PhoneDiscardGroupCall}
import std.collection.ArrayList
import std.time.DateTime

/**
 * 群组通话 API 服务 (TelegramEngine.Calls)
 *
 * 仅实现 CallService.cj 中不存在的 group call 管理功能。
 * 1:1 通话、通话历史、rateCall 等由 CallService 提供。
 *
 * 参考: Telegram-iOS TelegramEngineCalls.swift, GroupCalls.swift
 */
private var _callsServiceInstance: Option<CallsService> = None

public func getCallsService(): CallsService {
    match (_callsServiceInstance) {
        case Some(s) => s
        case None =>
            let s = CallsService()
            _callsServiceInstance = Some(s)
            s
    }
}

/**
 * 群组通话简要信息 — 供 UI 使用
 */
public class GroupCallInfo {
    public var callId: Int64 = 0
    public var accessHash: Int64 = 0
    public var participantCount: Int32 = 0
    public var participantsNextOffset: String = ""
}

/**
 * 群组通话参与者简要信息
 */
public class GroupCallParticipantInfo {
    public var peerId: Int64 = 0
    public var isMuted: Bool = false
    public var isCurrentUser: Bool = false
}

public class CallsService {

    /**
     * phone.getGroupCall — 获取群组通话信息
     * 参考: GroupCalls.swift _internal_getCurrentGroupCall
     */
    public func getGroupCall(callId: Int64, accessHash: Int64): Option<GroupCallInfo> {
        if (callId <= 0 || accessHash == 0) { return None }
        try {
            let client = getMTProtoClient()
            let req = PhoneGetGroupCall()
            req.callId = callId
            req.callAccessHash = accessHash
            req.limit = 4
            let responseData = client.sendRequest(req.toBytes())
            if (responseData.size < 4) { return None }
            let info = parseGroupCallResponse(responseData)
            return Some(info)
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[CallsService] getGroupCall failed")
            return None
        }
    }

    /**
     * phone.createGroupCall — 创建群组通话
     * peerId: 群组/频道 ID
     * isChannel: true=频道, false=群组
     * 参考: GroupCalls.swift _internal_createGroupCall
     */
    public func createGroupCall(peerId: Int64, peerAccessHash: Int64, isChannel: Bool, title: String, scheduleDate: Int32): Option<GroupCallInfo> {
        if (peerId <= 0) { return None }
        try {
            let client = getMTProtoClient()
            let req = PhoneCreateGroupCall()
            if (isChannel) {
                let peer = InputPeerChannel()
                peer.channelId = peerId
                peer.accessHash = peerAccessHash
                req.peer = peer
            } else {
                let peer = InputPeerChat()
                peer.chatId = peerId
                req.peer = peer
            }
            req.randomId = Int32(DateTime.nowUTC().toUnixTimeStamp().toMilliseconds() % 2147483647)
            req.title = title
            req.scheduleDate = scheduleDate
            let responseData = client.sendRequest(req.toBytes())
            if (responseData.size < 4) { return None }
            let info = parseCreateGroupCallResponse(responseData)
            return Some(info)
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[CallsService] createGroupCall failed")
            return None
        }
    }

    /**
     * phone.getGroupParticipants — 获取群组通话参与者列表
     * 参考: GroupCalls.swift getGroupCallParticipants
     */
    public func getGroupParticipants(callId: Int64, accessHash: Int64, offset: String, limit: Int32): ArrayList<GroupCallParticipantInfo> {
        let result = ArrayList<GroupCallParticipantInfo>()
        if (callId <= 0 || accessHash == 0) { return result }
        try {
            let client = getMTProtoClient()
            let req = PhoneGetGroupParticipants()
            req.callId = callId
            req.callAccessHash = accessHash
            req.offset = offset
            req.limit = if (limit > 0) { limit } else { 50 }
            let responseData = client.sendRequest(req.toBytes())
            if (responseData.size < 4) { return result }
            parseGroupParticipantsResponse(responseData, result)
            return result
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[CallsService] getGroupParticipants failed")
            return result
        }
    }

    /**
     * phone.leaveGroupCall — 离开群组通话
     * source: 离开来源标识，通常传 0
     */
    public func leaveGroupCall(callId: Int64, accessHash: Int64, source: Int32): Bool {
        if (callId <= 0 || accessHash == 0) { return false }
        try {
            let client = getMTProtoClient()
            let req = PhoneLeaveGroupCall()
            req.callId = callId
            req.callAccessHash = accessHash
            req.source = source
            let _ = client.sendRequest(req.toBytes())
            Hilog.info(0, "CjTelegram", "[CallsService] leaveGroupCall OK")
            return true
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[CallsService] leaveGroupCall failed")
            return false
        }
    }

    /**
     * phone.discardGroupCall — 结束群组通话（仅创建者可调用）
     */
    public func discardGroupCall(callId: Int64, accessHash: Int64): Bool {
        if (callId <= 0 || accessHash == 0) { return false }
        try {
            let client = getMTProtoClient()
            let req = PhoneDiscardGroupCall()
            req.callId = callId
            req.callAccessHash = accessHash
            let _ = client.sendRequest(req.toBytes())
            Hilog.info(0, "CjTelegram", "[CallsService] discardGroupCall OK")
            return true
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[CallsService] discardGroupCall failed")
            return false
        }
    }

    /**
     * 解析 phone.getGroupCall 响应
     * phone.groupCall#9d2270ed 含 call:GroupCall, participants, participantsNextOffset
     * Api.GroupCall.groupCall#edadbf37 含 flags, id, accessHash, participantsCount, ...
     */
    private func parseGroupCallResponse(data: Array<Byte>): GroupCallInfo {
        let info = GroupCallInfo()
        try {
            let d = TLDeserializer(data)
            let ctor = d.readUInt32()
            if (ctor == 0x9d2270ed) {
                let innerCtor = d.readUInt32()
                if (innerCtor == 0xEFB240F9) {
                    let flags = d.readInt32()
                    info.callId = d.readInt64()
                    info.accessHash = d.readInt64()
                    info.participantCount = d.readInt32()
                    if ((flags & (1 << 3)) != 0) { let _ = d.readString() }
                    if ((flags & (1 << 4)) != 0) { let _ = d.readInt32() }
                    if ((flags & (1 << 5)) != 0) { let _ = d.readInt32() }
                    if ((flags & (1 << 7)) != 0) { let _ = d.readInt32() }
                    if ((flags & (1 << 10)) != 0) { let _ = d.readInt32() }
                    let _ = d.readInt32()
                    let _ = d.readInt32()
                    if ((flags & (1 << 16)) != 0) { let _ = d.readString() }
                    if ((flags & (1 << 20)) != 0) { let _ = d.readInt64() }
                    if ((flags & (1 << 21)) != 0) { let _ = skipPeer(d) }
                }
            }
        } catch (_e: Exception) {
            Hilog.info(0, "CjTelegram", "[CallsService] parseGroupCallResponse failed")
        }
        return info
    }

    private func skipPeer(d: TLDeserializer): Unit {
        let ctor = d.readUInt32()
        if (ctor == 0x59511722) { let _ = d.readInt64() }
        else if (ctor == 0x36c6019a) { let _ = d.readInt64() }
        else if (ctor == 0xa2a4a718) { let _ = d.readInt64(); let _ = d.readInt64() }
    }

    /**
     * 解析 phone.createGroupCall 响应 — 返回 Updates
     * updates#74ae4240 含 updateGroupCall#74cda504 channel_id call:GroupCall
     * Api.GroupCall.groupCall#efb240f9 flags id accessHash participantsCount ...
     */
    private func parseCreateGroupCallResponse(data: Array<Byte>): GroupCallInfo {
        let info = GroupCallInfo()
        try {
            let d = TLDeserializer(data)
            let ctor = d.readUInt32()
            if (ctor == 0x74ae4240) {
                let _pts = d.readInt32()
                let _ptsCount = d.readInt32()
                let _qts = d.readInt32()
                let _date = d.readInt32()
                let _seq = d.readInt32()
                let vecCtor = d.readUInt32()
                if (vecCtor == 0x1cb5c415) {
                    let updateCount = d.readInt32()
                    var i: Int64 = 0
                    while (i < Int64(updateCount)) {
                        let updateCtor = d.readUInt32()
                        if (updateCtor == 0x74cda504) {
                            let _channelId = d.readInt64()
                            let innerCtor = d.readUInt32()
                            if (innerCtor == 0xEFB240F9) {
                                let flags = d.readInt32()
                                info.callId = d.readInt64()
                                info.accessHash = d.readInt64()
                                info.participantCount = d.readInt32()
                                if ((flags & (1 << 3)) != 0) { let _ = d.readString() }
                                if ((flags & (1 << 4)) != 0) { let _ = d.readInt32() }
                                if ((flags & (1 << 5)) != 0) { let _ = d.readInt32() }
                                if ((flags & (1 << 7)) != 0) { let _ = d.readInt32() }
                                if ((flags & (1 << 10)) != 0) { let _ = d.readInt32() }
                                let _ = d.readInt32()
                                let _ = d.readInt32()
                                if ((flags & (1 << 16)) != 0) { let _ = d.readString() }
                                if ((flags & (1 << 20)) != 0) { let _ = d.readInt64() }
                                if ((flags & (1 << 21)) != 0) { let _ = skipPeer(d) }
                                break
                            }
                        }
                        i = i + 1
                    }
                }
            }
        } catch (_e: Exception) {
            Hilog.info(0, "CjTelegram", "[CallsService] parseCreateGroupCallResponse failed")
        }
        return info
    }

    /**
     * 解析 phone.getGroupParticipants 响应
     * phone.groupParticipants#f1d8a316 count participants nextOffset chats users version
     * Api.GroupCallParticipant#2a46a63c flags peer date active_date source volume about raise_hand_rating video presentation
     */
    private func parseGroupParticipantsResponse(data: Array<Byte>, out: ArrayList<GroupCallParticipantInfo>): Unit {
        try {
            let d = TLDeserializer(data)
            let ctor = d.readUInt32()
            if (ctor == 0xf1d8a316) {
                let _count = d.readInt32()
                let vecCtor = d.readUInt32()
                if (vecCtor == 0x1cb5c415) {
                    let partCount = d.readInt32()
                    var i: Int64 = 0
                    while (i < Int64(partCount)) {
                        let partCtor = d.readUInt32()
                        if (partCtor == 0x2a46a63c) {
                            let flags = d.readInt32()
                            let peerCtor = d.readUInt32()
                            var peerId: Int64 = 0
                            if (peerCtor == 0x59511722) { peerId = d.readInt64() }
                            else if (peerCtor == 0x36c6019a) { peerId = d.readInt64() }
                            else if (peerCtor == 0xa2a4a718) { peerId = d.readInt64(); let _ = d.readInt64() }
                            let _date = d.readInt32()
                            if ((flags & 1) != 0) { let _ = d.readInt32() }
                            let _source = d.readInt32()
                            if ((flags & 2) != 0) { let _ = d.readInt32() }
                            if ((flags & 4) != 0) { let _ = d.readString() }
                            if ((flags & 8) != 0) { let _ = d.readInt64() }
                            if ((flags & 16) != 0) { skipGroupCallParticipantVideo(d) }
                            if ((flags & 32) != 0) { skipGroupCallParticipantVideo(d) }
                            if ((flags & 64) != 0) { let _ = d.readInt64() }
                            let p = GroupCallParticipantInfo()
                            p.peerId = peerId
                            p.isMuted = (flags & 1) != 0
                            out.add(p)
                        }
                        i = i + 1
                    }
                }
            }
        } catch (_e: Exception) {
            Hilog.info(0, "CjTelegram", "[CallsService] parseGroupParticipantsResponse failed")
        }
    }

    private func skipGroupCallParticipantVideo(d: TLDeserializer): Unit {
        let ctor = d.readUInt32()
        if (ctor == 0x67753ac8) {
            let _ = d.readInt32()
            let _ = d.readString()
            let vecCtor = d.readUInt32()
            if (vecCtor == 0x1cb5c415) {
                let n = d.readInt32()
                var j: Int64 = 0
                while (j < Int64(n)) {
                    let _ = d.readUInt32()
                    let _ = d.readString()
                    let _ = d.readUInt32()
                    let m = d.readInt32()
                    var k: Int64 = 0
                    while (k < Int64(m)) { let _ = d.readInt32(); k = k + 1 }
                    j = j + 1
                }
            }
            let _ = d.readInt32()
        }
    }
}
