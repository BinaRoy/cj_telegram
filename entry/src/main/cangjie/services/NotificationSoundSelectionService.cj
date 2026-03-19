package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.{
    getMTProtoClient,
    AccountGetSavedRingtones,
    AccountSaveRingtone,
    AccountUploadRingtone,
    InputDocument,
    TLDeserializer,
    TLConstructors
}
import std.collection.ArrayList

/**
 * 通知铃声选择服务（Phase NSND）
 *
 * 封装 account.getSavedRingtones、account.saveRingtone、account.uploadRingtone
 * 对应 iOS NotificationSoundSelectionUI
 *
 * TL 方法:
 *   - account.getSavedRingtones#e1902288 hash:long = account.SavedRingtones
 *   - account.saveRingtone#3dea5b03 id:InputDocument unsave:Bool = account.SavedRingtone
 *   - account.uploadRingtone#831a83a2 file:InputFile file_name:string mime_type:string = Document
 */
public func getNotificationSoundSelectionService(): NotificationSoundSelectionService {
    return NotificationSoundSelectionService()
}

/**
 * 铃声条目（从 Document 解析）
 */
public class RingtoneEntry {
    public var id: Int64 = 0
    public var accessHash: Int64 = 0
    public var fileReference: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var title: String = ""

    public func toString(): String {
        return "ringtone_${this.id}"
    }
}

private var _selectedSoundId: Int64 = 0
private var _selectedAccessHash: Int64 = 0
private var _selectedFileRef: Array<Byte> = Array<Byte>(0, repeat: 0)

public class NotificationSoundSelectionService {
    public func setSelectedSound(id: Int64, accessHash: Int64, fileRef: Array<Byte>): Unit {
        _selectedSoundId = id
        _selectedAccessHash = accessHash
        _selectedFileRef = fileRef
    }

    public func getSelectedSound(): (Int64, Int64, Array<Byte>) {
        return (_selectedSoundId, _selectedAccessHash, _selectedFileRef)
    }
    /**
     * 获取已保存的铃声列表
     * @param hash 缓存 hash，首次传 0
     * @return (ringtones, newHash) 或 (空列表, 0) 若失败
     */
    public func getSavedRingtones(hash: Int64): (ArrayList<RingtoneEntry>, Int64) {
        var result = ArrayList<RingtoneEntry>()
        var newHash: Int64 = 0
        try {
            let client = getMTProtoClient()
            let req = AccountGetSavedRingtones()
            req.hash = hash
            let data = client.sendRequest(req.toBytes())
            if (data.size >= 4) {
                let (parsed, h) = this.parseSavedRingtones(data)
                result = parsed
                newHash = h
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[NSND] getSavedRingtones error: ${e}")
        }
        return (result, newHash)
    }

    /**
     * 解析 account.savedRingtones#c1e92cc5 或 account.savedRingtonesNotModified#fbf6e8b1
     */
    private func parseSavedRingtones(data: Array<Byte>): (ArrayList<RingtoneEntry>, Int64) {
        var result = ArrayList<RingtoneEntry>()
        var hash: Int64 = 0
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == 0xfbf6e8b1) {
            return (result, 0)
        }
        if (ctor == 0xc1e92cc5) {
            hash = d.readInt64()
            let vecCtor = d.readUInt32()
            if (vecCtor == TLConstructors.VECTOR) {
                let count = d.readInt32()
                var i: Int32 = 0
                while (i < count) {
                    let entry = this.parseDocument(d)
                    if (entry.id != 0) {
                        result.add(entry)
                    }
                    i = i + 1
                }
            }
        } else if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            let errCode = d.readInt32()
            let errMsg = d.readString()
            Hilog.info(0, "CjTelegram", "[NSND] getSavedRingtones RPC error: ${errCode} ${errMsg}")
        }
        return (result, hash)
    }

    /**
     * 解析 document#8fd4c4d8 提取 id/access_hash/file_reference
     */
    private func parseDocument(d: TLDeserializer): RingtoneEntry {
        let entry = RingtoneEntry()
        let docCtor = d.readUInt32()
        if (docCtor == 0x36f8c871) {
            entry.id = d.readInt64()
            return entry
        }
        if (docCtor == 0x8fd4c4d8) {
            let flags = d.readInt32()
            entry.id = d.readInt64()
            entry.accessHash = d.readInt64()
            entry.fileReference = d.readBytes()
            let _ = d.readInt32()
            let _ = d.readString()
            let _ = d.readInt64()
            if ((flags & 1) != 0) {
                let vecC = d.readUInt32()
                if (vecC == TLConstructors.VECTOR) {
                    let thumbCount = d.readInt32()
                    var ti: Int32 = 0
                    while (ti < thumbCount) {
                        this.skipPhotoSize(d)
                        ti = ti + 1
                    }
                }
            }
            if ((flags & 2) != 0) {
                let vecC = d.readUInt32()
                if (vecC == TLConstructors.VECTOR) {
                    let vc = d.readInt32()
                    var vi: Int32 = 0
                    while (vi < vc) {
                        this.skipVideoSize(d)
                        vi = vi + 1
                    }
                }
            }
            let _ = d.readInt32()
            let attrVecC = d.readUInt32()
            if (attrVecC == TLConstructors.VECTOR) {
            let attrCount = d.readInt32()
            var ai: Int32 = 0
            while (ai < attrCount) {
                let attrCtor = d.readUInt32()
                if (attrCtor == 0x15590068) {
                    entry.title = d.readString()
                } else {
                    this.skipDocumentAttribute(d, attrCtor)
                }
                ai = ai + 1
            }
            }
        }
        return entry
    }

    private func skipPhotoSize(d: TLDeserializer): Unit {
        let c = d.readUInt32()
        if (c == 0x0e17e23c) {
            let _ = d.readString()
            return
        }
        if (c == 0x75c78e60 || c == 0x021e1ad6) {
            let _ = d.readString()
            let _ = d.readInt32()
            let _ = d.readInt32()
            let _ = d.readInt32()
            if (c == 0x021e1ad6) { let _ = d.readBytes() }
            return
        }
    }

    private func skipVideoSize(d: TLDeserializer): Unit {
        let c = d.readUInt32()
        if (c == 0xde33b094 || c == 0x7be31cfd) {
            let flags = d.readInt32()
            let _ = d.readString()
            let _ = d.readInt32()
            let _ = d.readInt32()
            let _ = d.readInt32()
            if ((flags & 1) != 0) { let _ = d.readDouble() }
            return
        }
        if (c == 0xf85c413c) {
            let _ = d.readInt64()
            let vecC = d.readUInt32()
            if (vecC == TLConstructors.VECTOR) {
                let n = d.readInt32()
                var i: Int32 = 0
                while (i < n) { let _ = d.readInt32(); i = i + 1 }
            }
            return
        }
    }

    private func skipDocumentAttribute(d: TLDeserializer, attrCtor: UInt32): Unit {
        if (attrCtor == 0x9852f9c6) {
            let af = d.readInt32()
            let _ = d.readInt32()
            if ((af & 1) != 0) { let _ = d.readString() }
            if ((af & 2) != 0) { let _ = d.readString() }
            if ((af & 4) != 0) { let _ = d.readBytes() }
        } else if (attrCtor == 0xd38ff1c2 || attrCtor == 0x43c57c48) {
            let vf = d.readInt32()
            let _ = d.readDouble()
            let _ = d.readInt32()
            let _ = d.readInt32()
            if ((vf & 4) != 0) { let _ = d.readInt32() }
            if ((vf & 16) != 0) { let _ = d.readDouble() }
            if ((vf & 32) != 0) { let _ = d.readString() }
        } else if (attrCtor == 0xef02ce6) {
            let _ = d.readInt32()
            let _ = d.readInt32()
            let _ = d.readInt32()
            let _ = d.readInt32()
        } else if (attrCtor == 0x15590068) {
            let _ = d.readString()
        } else if (attrCtor == 0x6319d612) {
            let _ = d.readString()
        }
    }

    /**
     * 保存铃声（将上传的 Document 加入收藏）
     * @param docId Document id
     * @param accessHash Document access_hash
     * @param fileReference Document file_reference
     * @return 是否成功
     */
    public func saveRingtone(docId: Int64, accessHash: Int64, fileReference: Array<Byte>): Bool {
        try {
            let client = getMTProtoClient()
            let inputDoc = InputDocument()
            inputDoc.id = docId
            inputDoc.accessHash = accessHash
            inputDoc.fileReference = fileReference
            let req = AccountSaveRingtone()
            req.id = inputDoc
            req.unsave = false
            let data = client.sendRequest(req.toBytes())
            if (data.size >= 4) {
                let d = TLDeserializer(data)
                let ctor = d.readUInt32()
                if (ctor == 0xb7263f6d || ctor == 0x1f307eb7) {
                    Hilog.info(0, "CjTelegram", "[NSND] saveRingtone success")
                    return true
                }
                if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                    let errCode = d.readInt32()
                    let errMsg = d.readString()
                    Hilog.info(0, "CjTelegram", "[NSND] saveRingtone RPC error: ${errCode} ${errMsg}")
                }
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[NSND] saveRingtone exception: ${e}")
        }
        return false
    }

    /**
     * 删除铃声（从收藏中移除）
     */
    public func deleteRingtone(docId: Int64, accessHash: Int64, fileReference: Array<Byte>): Bool {
        try {
            let client = getMTProtoClient()
            let inputDoc = InputDocument()
            inputDoc.id = docId
            inputDoc.accessHash = accessHash
            inputDoc.fileReference = fileReference
            let req = AccountSaveRingtone()
            req.id = inputDoc
            req.unsave = true
            let data = client.sendRequest(req.toBytes())
            if (data.size >= 4) {
                let d = TLDeserializer(data)
                let ctor = d.readUInt32()
                if (ctor == 0xb7263f6d) {
                    Hilog.info(0, "CjTelegram", "[NSND] deleteRingtone success")
                    return true
                }
                if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                    let errCode = d.readInt32()
                    let errMsg = d.readString()
                    Hilog.info(0, "CjTelegram", "[NSND] deleteRingtone RPC error: ${errCode} ${errMsg}")
                }
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[NSND] deleteRingtone exception: ${e}")
        }
        return false
    }

    /**
     * 上传自定义铃声
     * @param data 音频文件数据 (MP3/OGG)
     * @param fileName 文件名
     * @return (docId, accessHash, fileReference) 或 (0, 0, 空) 若失败
     */
    public func uploadRingtone(data: Array<Byte>, fileName: String): (Int64, Int64, Array<Byte>) {
        var docId: Int64 = 0
        var accessHash: Int64 = 0
        let emptyRef = Array<Byte>(0, repeat: 0)
        try {
            let inputFileOpt = getFileUploadService().uploadFile(data, fileName)
            match (inputFileOpt) {
                case Some(inputFile) =>
                    let client = getMTProtoClient()
                    let req = AccountUploadRingtone()
                    req.file = inputFile
                    req.fileName = fileName
                    req.mimeType = "audio/mpeg"
                    let resp = client.sendRequest(req.toBytes())
                    if (resp.size >= 4) {
                        let (id, ah, fr) = this.parseDocumentResponse(resp)
                        docId = id
                        accessHash = ah
                        return (id, ah, fr)
                    }
                case None =>
                    Hilog.info(0, "CjTelegram", "[NSND] uploadRingtone: FileUpload failed")
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[NSND] uploadRingtone exception: ${e}")
        }
        return (docId, accessHash, emptyRef)
    }

    private func parseDocumentResponse(data: Array<Byte>): (Int64, Int64, Array<Byte>) {
        var docId: Int64 = 0
        var accessHash: Int64 = 0
        var fileRef = Array<Byte>(0, repeat: 0)
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == 0x8fd4c4d8) {
            let flags = d.readInt32()
            docId = d.readInt64()
            accessHash = d.readInt64()
            fileRef = d.readBytes()
        } else if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            let errCode = d.readInt32()
            let errMsg = d.readString()
            Hilog.info(0, "CjTelegram", "[NSND] uploadRingtone RPC error: ${errCode} ${errMsg}")
        }
        return (docId, accessHash, fileRef)
    }
}
