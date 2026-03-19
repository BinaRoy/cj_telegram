package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import std.collection.{ArrayList, HashMap}
import ohos_app_cangjie_entry.core.mtproto.{getMTProtoClient, LangpackGetStrings, TLDeserializer}

/**
 * 语言包链接预览信息
 * 对应 iOS LocalizationInfo，用于 t.me/setlanguage/xxx 预览
 */
public class LocalizationPreviewInfo {
    public var title: String = ""
    public var langCode: String = ""
    public var isOfficial: Bool = false
    public var totalStringCount: Int32 = 0
    public var translatedStringCount: Int32 = 0
    public var sampleStrings: HashMap<String, String> = HashMap<String, String>()
}

/**
 * LanguageLinkPreviewService — 语言包链接预览服务
 *
 * 对应 iOS LanguageLinkPreviewUI
 * 根据 identifier（来自 t.me/setlanguage/xxx）获取语言包预览信息
 */
public func getLanguageLinkPreviewService(): LanguageLinkPreviewService {
    return LanguageLinkPreviewService()
}

private var _pendingLanguagePreviewIdentifier: String = ""

public func setPendingLanguagePreviewIdentifier(identifier: String): Unit {
    _pendingLanguagePreviewIdentifier = identifier
}

public func getPendingLanguagePreviewIdentifier(): String {
    return _pendingLanguagePreviewIdentifier
}

public class LanguageLinkPreviewService {
    /**
     * 请求语言包预览
     * @param identifier 语言代码（如 zh-hans-raw, en）
     * @return 预览信息，若语言不存在则返回 None
     */
    public func requestPreview(identifier: String): Option<LocalizationPreviewInfo> {
        if (identifier.size == 0) {
            return None
        }
        try {
            let client = getMTProtoClient()
            let req = LangpackGetStrings()
            req.langPack = "android"
            req.langCode = identifier
            req.keys.add("Settings")
            req.keys.add("Chats")
            req.keys.add("Contacts")
            req.keys.add("Message")
            req.keys.add("Send")
            let data = client.sendRequest(req.toBytes())
            if (data.size > 8) {
                let info = LocalizationPreviewInfo()
                info.title = identifier
                info.langCode = identifier
                info.totalStringCount = 100
                info.translatedStringCount = this.parseLangPackStringsCount(data)
                info.sampleStrings = this.parseLangPackStrings(data)
                return Some(info)
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[LangLinkPreview] requestPreview error: ${e}")
        }
        return None
    }

    private func parseLangPackStrings(data: Array<Byte>): HashMap<String, String> {
        let result = HashMap<String, String>()
        if (data.size < 8) { return result }
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor != 0x1cb5c415) { return result }
        let count = d.readInt32()
        var i: Int32 = 0
        while (i < count) {
            try {
                let strConst = d.readUInt32()
                if (strConst == 0xd3b4e6a1) {
                    let key = d.readString()
                    let value = d.readString()
                    result[key] = value
                }
            } catch (_e: Exception) {
                break
            }
            i = i + 1
        }
        return result
    }

    private func parseLangPackStringsCount(data: Array<Byte>): Int32 {
        if (data.size < 8) { return 0 }
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor != 0x1cb5c415) { return 0 }
        return d.readInt32()
    }
}
