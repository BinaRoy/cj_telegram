package ohos_app_cangjie_entry.core.mtproto

import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.models.ChatFolder
/**
 * TL API 响应类型定义
 * 
 * 对应 TelegramHarmony 的 TLResponses.ets
 */

// ==================== 认证响应 ====================

public enum SentCodeType {
    | App
    | Sms
    | Call
    | FlashCall
    | MissedCall
    | Unknown
}

/**
 * auth.sentCode 响应
 */
public class AuthSentCodeResponse {
    public var codeType: SentCodeType = SentCodeType.Unknown
    public var codeLength: Int32 = 0
    public var phoneCodeHash: String = ""
    public var timeout: Int32 = 0

    public static func deserialize(data: Array<Byte>): AuthSentCodeResponse {
        let r = AuthSentCodeResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()

        if (constructor == 0x5e002502) {
            let flags = d.readInt32()
            // 解析 SentCodeType（boxed）
            let codeTypeConstructor = d.readUInt32()
            r.codeType = parseSentCodeType(codeTypeConstructor, d)

            r.phoneCodeHash = d.readString()

            if ((flags & 2) != 0) {
                let _ = d.readUInt32() // nextType constructor
            }
            if ((flags & 4) != 0) {
                r.timeout = d.readInt32()
            }
        }

        return r
    }
}

func parseSentCodeType(constructor: UInt32, d: TLDeserializer): SentCodeType {
    // auth.sentCodeTypeApp#3dbb5986 length:int
    // auth.sentCodeTypeSms#c000bba2 length:int
    // auth.sentCodeTypeCall#5353e5a7 length:int
    if (constructor == 0x3dbb5986) {
        let _ = d.readInt32()
        return SentCodeType.App
    } else if (constructor == 0xc000bba2) {
        let _ = d.readInt32()
        return SentCodeType.Sms
    } else if (constructor == 0x5353e5a7) {
        let _ = d.readInt32()
        return SentCodeType.Call
    }
    return SentCodeType.Unknown
}

/**
 * auth.passwordRecovery#137948a5 email_pattern:string = auth.PasswordRecovery
 */
public class AuthPasswordRecoveryResponse {
    public var emailPattern: String = ""

    public static func deserialize(data: Array<Byte>): AuthPasswordRecoveryResponse {
        let r = AuthPasswordRecoveryResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor == 0x137948a5) {
            r.emailPattern = d.readString()
        }
        return r
    }
}

/**
 * auth.authorization 响应
 */
public class AuthAuthorizationResponse {
    public var signUpRequired: Bool = false
    public var user: Option<UserResponse> = None

    public static func deserialize(data: Array<Byte>): AuthAuthorizationResponse {
        let r = AuthAuthorizationResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()

        if (constructor == 0x44747e9a) {
            // auth.authorizationSignUpRequired
            r.signUpRequired = true
        } else if (constructor == 0x2ea2c0d4) {
            // auth.authorization
            let flags = d.readInt32()
            if ((flags & 2) != 0) {
                // setup_password_required
            }
            if ((flags & 4) != 0) {
                let _ = d.readInt32() // otherwise_relogin_days
            }
            if ((flags & 1) != 0) {
                let _ = d.readInt32() // tmp_sessions
            }
            if ((flags & 8) != 0) {
                let _ = d.readBytes() // future_auth_token
            }
            r.user = Some(UserResponse.deserializeBoxed(d))
        }

        return r
    }
}

/**
 * 用户响应
 */
public class UserResponse {
    public var id: Int64 = 0
    public var accessHash: Int64 = 0
    public var firstName: String = ""
    public var lastName: String = ""
    public var username: String = ""
    public var phone: String = ""
    public var isBot: Bool = false
    public var isSelf: Bool = false
    public var isContact: Bool = false
    public var isPremium: Bool = false
    public var isEmpty: Bool = false
    // User status fields
    public var isOnline: Bool = false
    public var wasOnline: Int32 = 0   // Unix timestamp (seconds) when user was last online
    public var statusType: String = "empty" // "online", "offline", "recently", "lastWeek", "lastMonth", "empty"
    // User profile photo fields (Phase L1)
    public var hasPhoto: Bool = false
    public var photoId: Int64 = 0
    public var photoDcId: Int32 = 0
    public var strippedThumb: Array<Byte> = Array<Byte>(0, repeat: 0)

    public static func deserializeBoxed(d: TLDeserializer): UserResponse {
        let constructor = d.readUInt32()
        return deserializeWithConstructor(constructor, d)
    }

    public static func deserializeWithConstructor(constructor: UInt32, d: TLDeserializer): UserResponse {
        let r = UserResponse()

        if (constructor == 0xd3bc4b7a) {
            // userEmpty
            r.isEmpty = true
            r.id = d.readInt64()
            Hilog.info(0, "CjTelegram", "[UserResponse] userEmpty id=${r.id}")
            return r
        }

        Hilog.info(0, "CjTelegram", "[UserResponse] constructor=${constructor}, offset=${d.getOffset()}")

        // user#317a5722 or user#20b1422 or user#215c4438
        let flags = d.readInt32()
        var flags2: Int32 = 0

        // Layer 188+ and 214 have flags2
        if (constructor == 0x317a5722 || constructor == 0x20b1422) {
            flags2 = d.readInt32()
        }

        r.id = d.readInt64()
        r.isSelf = (flags & (1 << 10)) != 0
        r.isContact = (flags & (1 << 11)) != 0
        r.isBot = (flags & (1 << 14)) != 0
        r.isPremium = (flags & (1 << 28)) != 0

        if ((flags & 1) != 0) { r.accessHash = d.readInt64() }
        if ((flags & 2) != 0) { r.firstName = d.readString() }
        if ((flags & 4) != 0) { r.lastName = d.readString() }
        if ((flags & 8) != 0) { r.username = d.readString() }
        if ((flags & 16) != 0) { r.phone = d.readString() }

        // 解析用户头像（Phase L1：不再跳过，提取 photoId/dcId/strippedThumb）
        if ((flags & 32) != 0) { parseUserProfilePhoto(d, r) }  // photo
        if ((flags & 64) != 0) { parseUserStatus(d, r) }  // status
        if ((flags & (1 << 14)) != 0) { let _ = d.readInt32() }  // bot_info_version
        if ((flags & (1 << 18)) != 0) { skipVector(d) }  // restriction_reason
        if ((flags & (1 << 19)) != 0) { let _ = d.readString() }  // bot_inline_placeholder
        if ((flags & (1 << 22)) != 0) { let _ = d.readString() }  // lang_code
        if ((flags & (1 << 30)) != 0) { skipEmojiStatus(d) }  // emoji_status
        if ((flags2 & 1) != 0) { skipVector(d) }  // usernames (flags2.0)
        if ((flags2 & (1 << 5)) != 0) { let _ = d.readInt32() }  // stories_max_id (flags2.5)
        if ((flags2 & (1 << 8)) != 0) { skipPeerColor(d) }  // color (flags2.8)
        if ((flags2 & (1 << 9)) != 0) { skipPeerColor(d) }  // profile_color (flags2.9)
        if ((flags2 & (1 << 12)) != 0) { let _ = d.readInt32() }  // bot_active_users (flags2.12)
        if ((flags2 & (1 << 14)) != 0) { let _ = d.readInt64() }  // bot_verification_icon (flags2.14)
        if ((flags2 & (1 << 15)) != 0) { let _ = d.readInt64() }  // send_paid_messages_stars (flags2.15)

        Hilog.info(0, "CjTelegram", "[UserResponse] Parsed: id=${r.id}, firstName='${r.firstName}', lastName='${r.lastName}', accessHash=${r.accessHash}")
        return r
    }
}

func parseUserProfilePhoto(d: TLDeserializer, user: UserResponse): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x4f11bae1) {
        Hilog.info(0, "CjTelegram", "[AVT] parse userId=${user.id}: photoEmpty")
        return
    }
    // userProfilePhoto#82d1f706
    let flags = d.readInt32()
    user.photoId = d.readInt64()
    if ((flags & 2) != 0) {
        user.strippedThumb = d.readBytes()
    }
    user.photoDcId = d.readInt32()
    user.hasPhoto = true
    Hilog.info(0, "CjTelegram", "[AVT] parse userId=${user.id}: hasPhoto=true photoId=${user.photoId} dc=${user.photoDcId} thumbSz=${user.strippedThumb.size} flags=${flags}")
}

// 保留跳过版本供 TLDialogs 等其他地方使用
func skipUserProfilePhoto(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x4f11bae1) {
        // userProfilePhotoEmpty
        return
    }
    // userProfilePhoto#82d1f706
    let flags = d.readInt32()
    let _ = d.readInt64() // photo_id
    if ((flags & 2) != 0) {
        let _ = d.readBytes() // stripped_thumb
    }
    let _ = d.readInt32() // dc_id
}

func parseUserStatus(d: TLDeserializer, user: UserResponse): Unit {
    let constructor = d.readUInt32()
    // userStatusEmpty#09d05049
    if (constructor == 0x09d05049) {
        user.statusType = "empty"
        return
    }
    // userStatusOnline#edb93949 - has expires:int
    if (constructor == 0xedb93949) {
        let _ = d.readInt32() // expires
        user.isOnline = true
        user.statusType = "online"
        return
    }
    // userStatusOffline#008c703f - has was_online:int
    if (constructor == 0x008c703f) {
        user.wasOnline = d.readInt32()
        user.isOnline = false
        user.statusType = "offline"
        return
    }
    // userStatusRecently - 新旧两版构造器:
    //   old: #e26f42f1, #7bf09fc
    //   new (Layer 188+): #7b197dc8 flags:# by_me:flags.0?true
    if (constructor == 0xe26f42f1 || constructor == 0x7bf09fc || constructor == 0x7b197dc8) {
        let _ = d.readInt32()  // flags
        user.statusType = "recently"
        return
    }
    // userStatusLastWeek - 新旧两版构造器:
    //   old: #77ebc742, #541a1d1a
    //   new (Layer 188+): #b393c580 flags:# by_me:flags.0?true
    if (constructor == 0x77ebc742 || constructor == 0x541a1d1a || constructor == 0xb393c580) {
        let _ = d.readInt32()  // flags
        user.statusType = "lastWeek"
        return
    }
    // userStatusLastMonth - 新旧两版构造器:
    //   old: #b197c698
    //   new (Layer 188+): #65899777 flags:# by_me:flags.0?true
    if (constructor == 0xb197c698 || constructor == 0x65899777) {
        let _ = d.readInt32()  // flags
        user.statusType = "lastMonth"
        return
    }
    // 未知 status - 安全回退：所有新版 status 都有 flags:int，消费它以保持 deserializer 位置正确
    Hilog.info(0, "CjTelegram", "[parseUserStatus] Unknown constructor: ${constructor}, consuming flags:int as fallback")
    let _ = d.readInt32()  // flags (安全回退)
}

// ==================== RPC 错误响应 ====================

public class RPCErrorResponse {
    public var errorCode: Int32 = 0
    public var errorMessage: String = ""

    public static func deserialize(data: Array<Byte>): RPCErrorResponse {
        let r = RPCErrorResponse()
        let d = TLDeserializer(data)
        let _ = d.readUInt32() // constructor
        r.errorCode = d.readInt32()
        r.errorMessage = d.readString()
        return r
    }
}

// ==================== Peer 响应 ====================

public class PeerResponse {
    public var type_: String = ""  // "user", "chat", "channel"
    public var id: Int64 = 0

    public static func deserializeBoxed(d: TLDeserializer): PeerResponse {
        let r = PeerResponse()
        let constructor = d.readUInt32()
        if (constructor == 0x59511722) {
            r.type_ = "user"
        } else if (constructor == 0x36c6019a) {
            r.type_ = "chat"
        } else if (constructor == 0xa2a5371e) {
            r.type_ = "channel"
        }
        r.id = d.readInt64()
        return r
    }
}

// ==================== Chat 响应 ====================

public class ChatResponse {
    public var id: Int64 = 0
    public var accessHash: Int64 = 0
    public var title: String = ""
    public var username: String = ""
    public var isChannel: Bool = false
    public var isMegagroup: Bool = false
    public var participantsCount: Int32 = 0

    public static func deserializeBoxed(d: TLDeserializer): ChatResponse {
        let constructor = d.readUInt32()
        return deserializeWithConstructor(constructor, d)
    }

    public static func deserializeWithConstructor(constructor: UInt32, d: TLDeserializer): ChatResponse {
        let r = ChatResponse()

        if (constructor == 0x29562865) {
            // chatEmpty
            r.id = d.readInt64()
            return r
        }

        if (constructor == 0x41cbf256) {
            // chat
            let flags = d.readInt32()
            r.id = d.readInt64()
            r.title = d.readString()
            skipChatPhoto(d) // photo
            r.participantsCount = d.readInt32()
            let _ = d.readInt32() // date
            let _ = d.readInt32() // version
            if ((flags & 64) != 0) { skipInputChannel(d) } // migrated_to
            if ((flags & (1 << 14)) != 0) { skipChatAdminRights(d) }
            if ((flags & (1 << 18)) != 0) { skipChatBannedRights(d) }
            return r
        }

        if (constructor == 0x6592a1a7) {
            // chatForbidden
            r.id = d.readInt64()
            r.title = d.readString()
            return r
        }

        // channel#fe685355 (Layer 214) 或 channel#1c32b11c (旧版本) - 严格匹配 TelegramHarmony
        if (constructor == 0xfe685355 || constructor == 0x1c32b11c) {
            r.isChannel = true
            let flags = d.readInt32()
            let flags2 = d.readInt32()
            r.id = d.readInt64()
            r.isMegagroup = (flags & 256) != 0  // bit 8
            if ((flags & 8192) != 0) { r.accessHash = d.readInt64() }  // bit 13
            r.title = d.readString()
            if ((flags & 64) != 0) { r.username = d.readString() }  // bit 6
            skipChatPhoto(d) // photo
            let _ = d.readInt32() // date
            // 严格按照 TelegramHarmony 顺序读取
            if ((flags & 512) != 0) { skipVector(d) }  // restriction_reason - bit 9
            if ((flags & 16384) != 0) { skipChatAdminRights(d) }  // admin_rights - bit 14
            if ((flags & 32768) != 0) { skipChatBannedRights(d) }  // banned_rights - bit 15
            if ((flags & 262144) != 0) { skipChatBannedRights(d) }  // default_banned_rights - bit 18
            if ((flags & 131072) != 0) { r.participantsCount = d.readInt32() }  // participants_count - bit 17
            // flags2 字段
            if ((flags2 & 1) != 0) { skipVector(d) }  // usernames - flags2 bit 0
            if ((flags2 & 16) != 0) { let _ = d.readInt32() }  // storiesMaxId - flags2 bit 4
            if ((flags2 & 128) != 0) { skipPeerColor(d) }  // color - flags2 bit 7
            if ((flags2 & 256) != 0) { skipPeerColor(d) }  // profileColor - flags2 bit 8
            if ((flags2 & 512) != 0) { skipEmojiStatus(d) }  // emojiStatus - flags2 bit 9
            if ((flags2 & 1024) != 0) { let _ = d.readInt32() }  // level - flags2 bit 10
            if ((flags2 & 2048) != 0) { let _ = d.readInt32() }  // subscriptionUntilDate - flags2 bit 11
            if ((flags2 & 8192) != 0) { let _ = d.readInt64() }  // botVerificationIcon - flags2 bit 13
            if ((flags2 & 16384) != 0) { let _ = d.readInt64() }  // sendPaidMessagesStars - flags2 bit 14
            if ((flags2 & 262144) != 0) { let _ = d.readInt64() }  // linkedMonoforumId - flags2 bit 18
            return r
        }

        if (constructor == 0x17d493d5) {
            // channelForbidden - 匹配 TelegramHarmony
            r.isChannel = true
            let flags = d.readInt32()
            r.id = d.readInt64()
            r.accessHash = d.readInt64()
            r.title = d.readString()
            if ((flags & 65536) != 0) { let _ = d.readInt32() }  // untilDate - bit 16
            return r
        }

        return r
    }
}

func skipChatPhoto(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x37c1011c) {
        // chatPhotoEmpty#37c1011c — no fields
        return
    }
    // chatPhoto#1c6e1c11
    let flags = d.readInt32()
    let _ = d.readInt64() // photo_id
    if ((flags & 2) != 0) { let _ = d.readBytes() } // stripped_thumb
    let _ = d.readInt32() // dc_id
}

func skipInputChannel(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0xee8c1e86) { return } // inputChannelEmpty
    if (constructor == 0xf35aec28) {
        // inputChannel
        let _ = d.readInt64() // channel_id
        let _ = d.readInt64() // access_hash
        return
    }
    if (constructor == 0x5b934f9d) {
        // inputChannelFromMessage
        skipInputPeer(d)  // peer
        let _ = d.readInt32() // msg_id
        let _ = d.readInt64() // channel_id
        return
    }
    // unknown - try basic skip
    let _ = d.readInt64() // channel_id
    let _ = d.readInt64() // access_hash
}

func skipInputPeer(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0x7f3b18ea) { return } // inputPeerEmpty
    if (constructor == 0x7da07ec9) { return } // inputPeerSelf
    if (constructor == 0xdde8a54c) {
        // inputPeerUser
        let _ = d.readInt64()
        let _ = d.readInt64()
        return
    }
    if (constructor == 0x35a95cb9) {
        // inputPeerChat
        let _ = d.readInt64()
        return
    }
    if (constructor == 0x27bcbbfc) {
        // inputPeerChannel
        let _ = d.readInt64()
        let _ = d.readInt64()
        return
    }
}

func skipChatAdminRights(d: TLDeserializer): Unit {
    let _ = d.readUInt32() // constructor
    let _ = d.readInt32() // flags
}

func skipChatBannedRights(d: TLDeserializer): Unit {
    let _ = d.readUInt32() // constructor
    let _ = d.readInt32() // flags
    let _ = d.readInt32() // until_date
}

/**
 * 跳过一个泛型 Vector（读取每个元素为 boxed TL object）
 * 适用于 Vector<RestrictionReason>, Vector<Username> 等
 */
func skipVector(d: TLDeserializer): Unit {
    let vectorConstructor = d.readUInt32()
    if (vectorConstructor != TLConstructors.VECTOR) {
        // 不是标准 vector，无法跳过
        return
    }
    let count = d.readInt32()
    for (_i in 0..Int64(count)) {
        skipBoxedObject(d)
    }
}

/**
 * 跳过一个 boxed TL object（读取 constructor + 根据类型跳过字段）
 * 用于通用跳过未知类型
 */
func skipBoxedObject(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    // RestrictionReason#d072acb4 platform:string reason:string text:string
    if (constructor == 0xd072acb4) {
        let _ = d.readString() // platform
        let _ = d.readString() // reason
        let _ = d.readString() // text
        return
    }
    // Username#b4073647 flags:# editable:flags.0?true active:flags.1?true username:string
    if (constructor == 0xb4073647) {
        let _ = d.readInt32() // flags
        let _ = d.readString() // username
        return
    }
    // 其他未知类型 - 无法安全跳过，什么都不做
}

/**
 * 跳过 EmojiStatus
 */
func skipEmojiStatus(d: TLDeserializer): Unit {
    // 严格匹配 TelegramHarmony
    let constructor = d.readUInt32()
    if (constructor == 0x2de11aae) {
        // emojiStatusEmpty
        return
    }
    // emojiStatus or emojiStatusUntil - 先读 documentId
    let _ = d.readInt64()  // documentId
    if (constructor == 0xfa30a8c7) {
        // emojiStatusUntil - 额外读 until:int
        let _ = d.readInt32()
        return
    }
}

/**
 * 跳过 PeerColor (boxed, with constructor)
 */
func skipPeerColor(d: TLDeserializer): Unit {
    // 严格匹配 TelegramHarmony：不检查 constructor，直接读取 flags 和字段
    let _ = d.readUInt32()  // constructor
    let flags = d.readInt32()
    if ((flags & 1) != 0) { let _ = d.readInt32() } // color
    if ((flags & 2) != 0) { let _ = d.readInt64() } // background_emoji_id
}

/**
 * 跳过 Vector<InputPeer>
 */
func skipVectorOfInputPeer(d: TLDeserializer): Unit {
    let vecCtor = d.readUInt32()
    if (vecCtor != TLConstructors.VECTOR) { return }
    let count = d.readInt32()
    for (_i in 0..Int64(count)) {
        skipInputPeer(d)
    }
}

/**
 * 跳过 Vector<MessageEntity>
 */
func skipVectorOfMessageEntity(d: TLDeserializer): Unit {
    let vecCtor = d.readUInt32()
    if (vecCtor != TLConstructors.VECTOR) { return }
    let count = d.readInt32()
    for (_i in 0..Int64(count)) {
        skipMessageEntity(d)
    }
}

/**
 * 跳过 TextWithEntities
 */
func skipTextWithEntities(d: TLDeserializer): Unit {
    let ctor = d.readUInt32()
    if (ctor != 0x751f3146) {
        // 非 textWithEntities，尝试跳过：string + vector
        let _ = d.readString()
        skipVectorOfMessageEntity(d)
        return
    }
    let _ = d.readString() // text
    skipVectorOfMessageEntity(d)
}

/**
 * 跳过 TextWithEntities 的剩余部分（constructor 已读取且非 textWithEntities 时）
 */
func skipTextWithEntitiesRemainder(d: TLDeserializer): Unit {
    let _ = d.readString()
    skipVectorOfMessageEntity(d)
}

/**
 * 解析单个 DialogFilter 为 ChatFolder
 * dialogFilter#aa472651 flags:# ... id:int title:TextWithEntities emoticon:flags.25?string ...
 */
func parseDialogFilter(d: TLDeserializer): ChatFolder {
    let folder = ChatFolder()
    let constructor = d.readUInt32()
    if (constructor != 0xaa472651) { return folder } // dialogFilter
    let flags = d.readInt32()
    folder.id = d.readInt32()
    // title: TextWithEntities
    let titleCtor = d.readUInt32()
    if (titleCtor == 0x751f3146) {
        folder.name = d.readString()
        skipVectorOfMessageEntity(d)
    } else {
        skipTextWithEntitiesRemainder(d)
    }
    if ((flags & (1 << 25)) != 0) {
        folder.icon = d.readString()
    }
    if ((flags & (1 << 27)) != 0) {
        let _ = d.readInt32() // color
    }
    skipVectorOfInputPeer(d)  // pinned_peers
    skipVectorOfInputPeer(d)  // include_peers
    skipVectorOfInputPeer(d)  // exclude_peers
    return folder
}

/**
 * 跳过 DialogFilter（当不需要解析时）
 */
func skipDialogFilter(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor != 0xaa472651) { return }
    let flags = d.readInt32()
    let _ = d.readInt32() // id
    skipTextWithEntities(d)  // title
    if ((flags & (1 << 25)) != 0) { let _ = d.readString() } // emoticon
    if ((flags & (1 << 27)) != 0) { let _ = d.readInt32() } // color
    skipVectorOfInputPeer(d)
    skipVectorOfInputPeer(d)
    skipVectorOfInputPeer(d)
}

/**
 * messages.DialogFilters 响应
 * messages.dialogFilters#2ad93719 flags:# tags_enabled:flags.0?true filters:Vector<DialogFilter>
 */
public class DialogFiltersResponse {
    public var filters: ArrayList<ChatFolder> = ArrayList<ChatFolder>()

    public static func deserialize(data: Array<Byte>): DialogFiltersResponse {
        let r = DialogFiltersResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor != 0x2ad93719) { return r } // messages.dialogFilters
        let flags = d.readInt32()
        if ((flags & 1) != 0) {
            let _ = d.readUInt32() // tags_enabled (boolTrue)
        }
        let vecCtor = d.readUInt32()
        if (vecCtor == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                let folder = parseDialogFilter(d)
                r.filters.add(folder)
            }
        }
        return r
    }
}

// ==================== Phase B: 联系人列表响应 ====================

/**
 * contacts.contacts 响应 — 联系人列表
 * 对应 TelegramHarmony TLResponses.ets
 */
public class ContactsContactsResponse {
    public var contactUserIds: ArrayList<Int64> = ArrayList<Int64>()
    public var users: ArrayList<UserResponse> = ArrayList<UserResponse>()
    public var savedCount: Int32 = 0

    public static func deserialize(data: Array<Byte>): ContactsContactsResponse {
        let r = ContactsContactsResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()

        // contacts.contactsNotModified#b74ba9d2
        if (constructor == 0xb74ba9d2) {
            Hilog.info(0, "CjTelegram", "[ContactsResponse] contactsNotModified")
            return r
        }

        // contacts.contacts#eae87e42
        if (constructor == 0xeae87e42) {
            // contacts: Vector<Contact>
            let vecConst = d.readUInt32()
            if (vecConst == TLConstructors.VECTOR) {
                let count = d.readInt32()
                Hilog.info(0, "CjTelegram", "[ContactsResponse] Parsing ${count} contacts")
                for (_i in 0..Int64(count)) {
                    // contact#145ade0b user_id:long mutual:Bool
                    let _ = d.readUInt32()  // constructor
                    let userId = d.readInt64()
                    let _ = d.readUInt32()  // mutual (Bool boxed)
                    r.contactUserIds.add(userId)
                }
            }

            // saved_count
            r.savedCount = d.readInt32()

            // users: Vector<User>
            let usersVecConst = d.readUInt32()
            if (usersVecConst == TLConstructors.VECTOR) {
                let usersCount = d.readInt32()
                Hilog.info(0, "CjTelegram", "[ContactsResponse] Parsing ${usersCount} users")
                for (_i in 0..Int64(usersCount)) {
                    try {
                        r.users.add(UserResponse.deserializeBoxed(d))
                    } catch (e: Exception) {
                        Hilog.info(0, "CjTelegram", "[ContactsResponse] Error parsing user: ${e}")
                        break
                    }
                }
            }

            Hilog.info(0, "CjTelegram", "[ContactsResponse] Done: ${r.contactUserIds.size} contacts, ${r.users.size} users")
        }

        return r
    }
}

/**
 * contacts.found 响应 — 联系人搜索结果
 */
public class ContactsFoundResponse {
    public var users: ArrayList<UserResponse> = ArrayList<UserResponse>()
    public var chats: ArrayList<ChatResponse> = ArrayList<ChatResponse>()

    public static func deserialize(data: Array<Byte>): ContactsFoundResponse {
        let r = ContactsFoundResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()

        // contacts.found#b3134d9d my_results:Vector<Peer> results:Vector<Peer> chats:Vector<Chat> users:Vector<User>
        if (constructor == 0xb3134d9d) {
            // my_results: Vector<Peer>
            let myVec = d.readUInt32()
            if (myVec == TLConstructors.VECTOR) {
                let myCount = d.readInt32()
                for (_i in 0..Int64(myCount)) {
                    let _ = PeerResponse.deserializeBoxed(d)
                }
            }
            // results: Vector<Peer>
            let resVec = d.readUInt32()
            if (resVec == TLConstructors.VECTOR) {
                let resCount = d.readInt32()
                for (_i in 0..Int64(resCount)) {
                    let _ = PeerResponse.deserializeBoxed(d)
                }
            }
            // chats: Vector<Chat>
            let chatsVec = d.readUInt32()
            if (chatsVec == TLConstructors.VECTOR) {
                let chatsCount = d.readInt32()
                for (_i in 0..Int64(chatsCount)) {
                    try { r.chats.add(ChatResponse.deserializeBoxed(d)) } catch (_e: Exception) { break }
                }
            }
            // users: Vector<User>
            let usersVec = d.readUInt32()
            if (usersVec == TLConstructors.VECTOR) {
                let usersCount = d.readInt32()
                for (_i in 0..Int64(usersCount)) {
                    try { r.users.add(UserResponse.deserializeBoxed(d)) } catch (_e: Exception) { break }
                }
            }
        }

        return r
    }
}

// ==================== 联系人导入响应 ====================

/**
 * contacts.importedContacts 响应
 * 返回导入结果，包含已注册 Telegram 的用户列表
 */
public class ContactsImportedContactsResponse {
    public var importedCount: Int32 = 0
    public var users: ArrayList<UserResponse> = ArrayList<UserResponse>()
    public var retryContacts: ArrayList<Int64> = ArrayList<Int64>()

    public static func deserialize(data: Array<Byte>): ContactsImportedContactsResponse {
        let r = ContactsImportedContactsResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()

        // contacts.importedContacts#77d01c3b
        if (constructor == 0x77d01c3b) {
            // imported: Vector<ImportedContact>
            let impVec = d.readUInt32()
            if (impVec == TLConstructors.VECTOR) {
                let impCount = d.readInt32()
                r.importedCount = impCount
                for (_i in 0..Int64(impCount)) {
                    // importedContact#c13e3c50 user_id:long client_id:long
                    let _ = d.readUInt32()  // constructor
                    let _ = d.readInt64()   // user_id
                    let _ = d.readInt64()   // client_id
                }
            }

            // popular_invites: Vector<PopularContact>
            let popVec = d.readUInt32()
            if (popVec == TLConstructors.VECTOR) {
                let popCount = d.readInt32()
                for (_i in 0..Int64(popCount)) {
                    // popularContact#5ce14175 client_id:long importers:int
                    let _ = d.readUInt32()  // constructor
                    let _ = d.readInt64()   // client_id
                    let _ = d.readInt32()   // importers
                }
            }

            // retry_contacts: Vector<long>
            let retryVec = d.readUInt32()
            if (retryVec == TLConstructors.VECTOR) {
                let retryCount = d.readInt32()
                for (_i in 0..Int64(retryCount)) {
                    r.retryContacts.add(d.readInt64())
                }
            }

            // users: Vector<User>
            let usersVec = d.readUInt32()
            if (usersVec == TLConstructors.VECTOR) {
                let usersCount = d.readInt32()
                for (_i in 0..Int64(usersCount)) {
                    try {
                        r.users.add(UserResponse.deserializeBoxed(d))
                    } catch (e: Exception) {
                        Hilog.info(0, "CjTelegram", "[ImportedContacts] Error parsing user: ${e}")
                        break
                    }
                }
            }

            Hilog.info(0, "CjTelegram", "[ImportedContacts] imported=${r.importedCount}, users=${r.users.size}")
        }

        return r
    }
}

// ==================== Phase K: 通话响应 ====================

/**
 * 通话连接信息
 */
public class PhoneConnectionResponse {
    public var id: Int64 = 0
    public var ip: String = ""
    public var ipv6: String = ""
    public var port: Int32 = 0
    public var peerTag: Array<Byte> = Array<Byte>(0, repeat: 0)
    // WebRTC fields
    public var isWebrtc: Bool = false
    public var username: String = ""
    public var password: String = ""
    public var turn: Bool = false
    public var stun: Bool = false
}

/**
 * 通话响应 — phone.PhoneCall wrapper
 * 包含 phoneCall* 对象 + users vector
 */
public class PhoneCallResponse {
    // 通话状态类型
    public var callType: String = "empty"  // empty, waiting, requested, accepted, active, discarded

    // 通话基本信息
    public var callId: Int64 = 0
    public var accessHash: Int64 = 0
    public var date: Int32 = 0
    public var adminId: Int64 = 0   // 发起方
    public var participantId: Int64 = 0  // 接听方
    public var isVideo: Bool = false

    // DH 数据
    public var gAHash: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var gA: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var gB: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var keyFingerprint: Int64 = 0

    // 连接信息 (active 状态)
    public var connections: ArrayList<PhoneConnectionResponse> = ArrayList<PhoneConnectionResponse>()

    // 协议信息
    public var minLayer: Int32 = 0
    public var maxLayer: Int32 = 0

    // 结束信息 (discarded 状态)
    public var discardReason: String = ""  // hangup, busy, disconnect, missed
    public var duration: Int32 = 0
    public var needRating: Bool = false
    public var needDebug: Bool = false

    // 收到时间 (waiting 状态)
    public var receiveDate: Int32 = 0

    // users
    public var users: ArrayList<UserResponse> = ArrayList<UserResponse>()

    /**
     * 解析 phone.phoneCall 响应
     * phone.phoneCall#ec82e140 phone_call:PhoneCall users:Vector<User>
     */
    public static func deserialize(data: Array<Byte>): PhoneCallResponse {
        let r = PhoneCallResponse()
        let d = TLDeserializer(data)
        let outerConstructor = d.readUInt32()

        // phone.phoneCall#ec82e140
        if (outerConstructor == 0xec82e140) {
            // phoneCall 对象 (boxed)
            parsePhoneCall(d, r)

            // users vector
            let usersVec = d.readUInt32()
            if (usersVec == TLConstructors.VECTOR) {
                let usersCount = d.readInt32()
                for (_i in 0..Int64(usersCount)) {
                    try {
                        r.users.add(UserResponse.deserializeBoxed(d))
                    } catch (_e: Exception) {
                        break
                    }
                }
            }
        }

        return r
    }
}

/**
 * 解析 phoneCall 对象（boxed，带 constructor）
 */
func parsePhoneCall(d: TLDeserializer, r: PhoneCallResponse): Unit {
    let constructor = d.readUInt32()

    if (constructor == 0x5366c915) {
        // phoneCallEmpty#5366c915 id:long
        r.callType = "empty"
        r.callId = d.readInt64()
    } else if (constructor == 0xc5226f17) {
        // phoneCallWaiting#c5226f17 flags:# video:flags.6 id:long access_hash:long date:int
        //   admin_id:long participant_id:long protocol:PhoneCallProtocol receive_date:flags.0?int
        r.callType = "waiting"
        let flags = d.readInt32()
        r.isVideo = (flags & (1 << 6)) != 0
        r.callId = d.readInt64()
        r.accessHash = d.readInt64()
        r.date = d.readInt32()
        r.adminId = d.readInt64()
        r.participantId = d.readInt64()
        // skip protocol
        skipPhoneCallProtocol(d)
        if ((flags & 1) != 0) {
            r.receiveDate = d.readInt32()
        }
    } else if (constructor == 0x14b0ed0c) {
        // phoneCallRequested#14b0ed0c flags:# video:flags.6 id:long access_hash:long date:int
        //   admin_id:long participant_id:long g_a_hash:bytes protocol:PhoneCallProtocol
        r.callType = "requested"
        let flags = d.readInt32()
        r.isVideo = (flags & (1 << 6)) != 0
        r.callId = d.readInt64()
        r.accessHash = d.readInt64()
        r.date = d.readInt32()
        r.adminId = d.readInt64()
        r.participantId = d.readInt64()
        r.gAHash = d.readBytes()
        skipPhoneCallProtocol(d)
    } else if (constructor == 0x3660c311) {
        // phoneCallAccepted#3660c311 flags:# video:flags.6 id:long access_hash:long date:int
        //   admin_id:long participant_id:long g_b:bytes protocol:PhoneCallProtocol
        r.callType = "accepted"
        let flags = d.readInt32()
        r.isVideo = (flags & (1 << 6)) != 0
        r.callId = d.readInt64()
        r.accessHash = d.readInt64()
        r.date = d.readInt32()
        r.adminId = d.readInt64()
        r.participantId = d.readInt64()
        r.gB = d.readBytes()
        skipPhoneCallProtocol(d)
    } else if (constructor == 0x30535AF5 || constructor == 0x967f7c67) {
        // phoneCall#30535af5 (current layer) / phoneCall#967f7c67 (legacy)
        // flags:# p2p_allowed:flags.5 video:flags.6 id:long access_hash:long
        //   date:int admin_id:long participant_id:long g_a_or_b:bytes key_fingerprint:long
        //   protocol:PhoneCallProtocol connections:Vector<PhoneConnection> start_date:int
        //   custom_parameters:flags.7?DataJSON  (新增字段, 仅 0x30535AF5)
        r.callType = "active"
        let flags = d.readInt32()
        r.isVideo = (flags & (1 << 6)) != 0
        r.callId = d.readInt64()
        r.accessHash = d.readInt64()
        r.date = d.readInt32()
        r.adminId = d.readInt64()
        r.participantId = d.readInt64()
        r.gA = d.readBytes()  // g_a_or_b
        r.keyFingerprint = d.readInt64()
        skipPhoneCallProtocol(d)
        // connections vector
        let connVec = d.readUInt32()
        if (connVec == TLConstructors.VECTOR) {
            let connCount = d.readInt32()
            for (_i in 0..Int64(connCount)) {
                r.connections.add(parsePhoneConnection(d))
            }
        }
        // start_date:int
        try { let _ = d.readInt32() } catch (_: Exception) {}
        // custom_parameters:flags.7?DataJSON (仅 0x30535AF5)
        if (constructor == 0x30535AF5 && (flags & (1 << 7)) != 0) {
            try {
                let _ = d.readUInt32()  // dataJSON constructor
                let _ = d.readString()  // data string
            } catch (_: Exception) {}
        }
    } else if (constructor == 0x50ca4de1) {
        // phoneCallDiscarded#50ca4de1 flags:# need_rating:flags.2 need_debug:flags.3
        //   video:flags.6 id:long reason:flags.0?PhoneCallDiscardReason duration:flags.1?int
        r.callType = "discarded"
        let flags = d.readInt32()
        r.needRating = (flags & (1 << 2)) != 0
        r.needDebug = (flags & (1 << 3)) != 0
        r.isVideo = (flags & (1 << 6)) != 0
        r.callId = d.readInt64()
        if ((flags & 1) != 0) {
            let reasonConstructor = d.readUInt32()
            r.discardReason = parseDiscardReason(reasonConstructor)
        }
        if ((flags & 2) != 0) {
            r.duration = d.readInt32()
        }
    }
}

/**
 * 解析 PhoneConnection
 */
func parsePhoneConnection(d: TLDeserializer): PhoneConnectionResponse {
    let conn = PhoneConnectionResponse()
    let constructor = d.readUInt32()

    if (constructor == 0x9cc123c7) {
        // phoneConnection#9cc123c7 flags:# tcp:flags.0 id:long ip:string ipv6:string port:int peer_tag:bytes
        let flags = d.readInt32()
        let _ = flags
        conn.id = d.readInt64()
        conn.ip = d.readString()
        conn.ipv6 = d.readString()
        conn.port = d.readInt32()
        conn.peerTag = d.readBytes()
    } else if (constructor == 0x635fe375) {
        // phoneConnectionWebrtc#635fe375 flags:# turn:flags.0 stun:flags.1
        //   id:long ip:string ipv6:string port:int username:string password:string
        let flags = d.readInt32()
        conn.isWebrtc = true
        conn.turn = (flags & 1) != 0
        conn.stun = (flags & 2) != 0
        conn.id = d.readInt64()

        // === DIAGNOSTIC: dump raw hex at ip field position ===
        let ipOffset = d.getOffset()
        let ipHex = d.dumpHex(64)  // dump 64 bytes from current position
        Hilog.info(0, "CjTelegram", "[parsePhoneConnection] WebRTC id=${conn.id} flags=${flags}")
        Hilog.info(0, "CjTelegram", "[parsePhoneConnection] ip starts at offset=${ipOffset}, hex: ${ipHex}")

        conn.ip = d.readString()
        let ipv6Offset = d.getOffset()
        Hilog.info(0, "CjTelegram", "[parsePhoneConnection] ip='${conn.ip}' (${conn.ip.size} chars), next offset=${ipv6Offset}")

        conn.ipv6 = d.readString()
        let portOffset = d.getOffset()
        Hilog.info(0, "CjTelegram", "[parsePhoneConnection] ipv6='${conn.ipv6}' (${conn.ipv6.size} chars), next offset=${portOffset}")

        conn.port = d.readInt32()
        Hilog.info(0, "CjTelegram", "[parsePhoneConnection] port=${conn.port}")

        conn.username = d.readString()
        Hilog.info(0, "CjTelegram", "[parsePhoneConnection] username='${conn.username}' (${conn.username.size} chars)")

        conn.password = d.readString()
        Hilog.info(0, "CjTelegram", "[parsePhoneConnection] password='${conn.password.size} chars'")
    } else {
        Hilog.info(0, "CjTelegram", "[parsePhoneConnection] UNKNOWN constructor=${constructor}")
    }

    return conn
}

/**
 * 跳过 PhoneCallProtocol
 */
func skipPhoneCallProtocol(d: TLDeserializer): Unit {
    let constructor = d.readUInt32()
    if (constructor == 0xfc878fc8) {
        let _ = d.readInt32()  // flags
        let _ = d.readInt32()  // min_layer
        let _ = d.readInt32()  // max_layer
        // library_versions vector
        let vecConstructor = d.readUInt32()
        if (vecConstructor == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                let _ = d.readString()
            }
        }
    }
}

/**
 * 解析通话结束原因
 */
func parseDiscardReason(constructor: UInt32): String {
    if (constructor == 0x85e42301) { return "missed" }
    if (constructor == 0xe095c1a0) { return "disconnect" }
    if (constructor == 0xfaf7e8c9) { return "busy" }
    return "hangup"  // 0x57adc690
}

// ==================== 联系人响应（已有）====================

public class ContactsResolvedPeerResponse {
    public var peer: PeerResponse = PeerResponse()
    public var chats: ArrayList<ChatResponse> = ArrayList<ChatResponse>()
    public var users: ArrayList<UserResponse> = ArrayList<UserResponse>()

    public static func deserialize(data: Array<Byte>): ContactsResolvedPeerResponse {
        let r = ContactsResolvedPeerResponse()
        let d = TLDeserializer(data)
        let _ = d.readUInt32() // constructor
        r.peer = PeerResponse.deserializeBoxed(d)

        // chats vector
        let _ = d.readUInt32() // vector
        let chatsCount = d.readInt32()
        for (_i in 0..Int64(chatsCount)) {
            r.chats.add(ChatResponse.deserializeBoxed(d))
        }

        // users vector
        let _ = d.readUInt32() // vector
        let usersCount = d.readInt32()
        for (_i in 0..Int64(usersCount)) {
            r.users.add(UserResponse.deserializeBoxed(d))
        }

        return r
    }
}

// ==================== DH Config Response ====================

/**
 * messages.DhConfig 响应
 * 
 * messages.dhConfig#2c221edd g:int p:bytes version:int random:bytes
 * messages.dhConfigNotModified#c0e24635 random:bytes
 */
public class DhConfigResponse {
    public var g: Int32 = 0
    public var p: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var version: Int32 = 0
    public var random: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var isModified: Bool = false

    public static func deserialize(data: Array<Byte>): DhConfigResponse {
        let r = DhConfigResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()

        if (constructor == 0x2c221edd) {
            // messages.dhConfig
            r.isModified = true
            r.g = d.readInt32()
            r.p = d.readBytes()
            r.version = d.readInt32()
            r.random = d.readBytes()
        } else if (constructor == 0xc0e24635) {
            // messages.dhConfigNotModified
            r.isModified = false
            r.random = d.readBytes()
        }

        return r
    }
}

// ==================== Updates State Response ====================

/**
 * updates.state#a56c2a3e pts:int qts:int date:int seq:int unread_count:int
 */
public class UpdatesStateResponse {
    public var pts: Int32 = 0
    public var qts: Int32 = 0
    public var date: Int32 = 0
    public var seq: Int32 = 0
    public var unreadCount: Int32 = 0

    public static func deserialize(data: Array<Byte>): UpdatesStateResponse {
        let r = UpdatesStateResponse()
        if (data.size < 4) { return r }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == 0xa56c2a3e) {
            r.pts = d.readInt32()
            r.qts = d.readInt32()
            r.date = d.readInt32()
            r.seq = d.readInt32()
            r.unreadCount = d.readInt32()
        }
        return r
    }
}

// ==================== Phase R2: Updates Difference Response ====================

/**
 * updates.differenceEmpty#5d75a138 date:int seq:int
 * updates.difference#00f49d63 new_messages:Vector<Message> new_encrypted_messages:Vector<EncryptedMessage>
 *   other_updates:Vector<Update> chats:Vector<Chat> users:Vector<User> state:updates.State
 * updates.differenceSlice#a8fb1981 (same as difference but with intermediate_state)
 * updates.differenceTooLong#4afe8f6d pts:int
 *
 * 解析 getDifference 的响应，提取新消息和更新后的同步状态。
 */
public class UpdatesDifferenceResponse {
    // 响应类型
    public var responseType: String = "unknown"  // "empty", "difference", "differenceSlice", "differenceTooLong"
    
    // 新消息 (TLMessage 列表)
    public var newMessages: ArrayList<TLMessage> = ArrayList<TLMessage>()
    
    // 用户和聊天缓存
    public var users: ArrayList<UserResponse> = ArrayList<UserResponse>()
    public var chats: ArrayList<ChatResponse> = ArrayList<ChatResponse>()
    
    // 更新后的同步状态
    public var pts: Int32 = 0
    public var qts: Int32 = 0
    public var date: Int32 = 0
    public var seq: Int32 = 0
    
    // 是否还有更多差异需要拉取 (differenceSlice)
    public var hasMore: Bool = false
    
    // differenceTooLong 时的 pts
    public var tooLongPts: Int32 = 0

    public static func deserialize(data: Array<Byte>): UpdatesDifferenceResponse {
        let r = UpdatesDifferenceResponse()
        if (data.size < 4) { return r }
        let d = TLDeserializer(data)
        
        // 可能包裹在 gzip 或 rpc_result 中，直接读构造器
        let ctor = d.readUInt32()
        
        // differenceEmpty
        if (ctor == 0x5d75a138) {
            r.responseType = "empty"
            r.date = d.readInt32()
            r.seq = d.readInt32()
            return r
        }
        
        // differenceTooLong
        if (ctor == 0x4afe8f6d) {
            r.responseType = "differenceTooLong"
            r.tooLongPts = d.readInt32()
            r.pts = r.tooLongPts
            return r
        }
        
        // difference or differenceSlice
        if (ctor == 0x00f49d63 || ctor == 0xa8fb1981) {
            r.responseType = if (ctor == 0x00f49d63) { "difference" } else { "differenceSlice" }
            r.hasMore = (ctor == 0xa8fb1981)
            
            // new_messages: Vector<Message>
            let msgVecCtor = d.readUInt32()
            if (msgVecCtor == TLConstructors.VECTOR) {
                let msgCount = d.readInt32()
                for (_i in 0..Int64(msgCount)) {
                    let msg = TLMessage.deserializeBoxed(d)
                    if (msg.id != 0) {
                        r.newMessages.add(msg)
                    }
                }
            }
            
            // new_encrypted_messages: Vector<EncryptedMessage> — 跳过
            let encVecCtor = d.readUInt32()
            if (encVecCtor == TLConstructors.VECTOR) {
                let encCount = d.readInt32()
                for (_i in 0..Int64(encCount)) {
                    // 跳过 EncryptedMessage — 先读构造器判断大小
                    skipEncryptedMessage(d)
                }
            }
            
            // other_updates: Vector<Update> — 跳过（复杂类型，R3 再处理）
            let updVecCtor = d.readUInt32()
            if (updVecCtor == TLConstructors.VECTOR) {
                let updCount = d.readInt32()
                for (_i in 0..Int64(updCount)) {
                    skipUpdate(d)
                }
            }
            
            // chats: Vector<Chat>
            let chatVecCtor = d.readUInt32()
            if (chatVecCtor == TLConstructors.VECTOR) {
                let chatCount = d.readInt32()
                for (_i in 0..Int64(chatCount)) {
                    let chat = ChatResponse.deserializeBoxed(d)
                    r.chats.add(chat)
                }
            }
            
            // users: Vector<User>
            let userVecCtor = d.readUInt32()
            if (userVecCtor == TLConstructors.VECTOR) {
                let userCount = d.readInt32()
                for (_i in 0..Int64(userCount)) {
                    let user = UserResponse.deserializeBoxed(d)
                    r.users.add(user)
                }
            }
            
            // state / intermediate_state: updates.State
            let stateCtor = d.readUInt32()
            if (stateCtor == 0xa56c2a3e) {
                r.pts = d.readInt32()
                r.qts = d.readInt32()
                r.date = d.readInt32()
                r.seq = d.readInt32()
                let _ = d.readInt32()  // unread_count
            }
            
            return r
        }
        
        return r
    }
}

/**
 * 跳过 EncryptedMessage (简单实现 — 读构造器 + 基本字段)
 */
func skipEncryptedMessage(d: TLDeserializer): Unit {
    let ctor = d.readUInt32()
    // encryptedMessage#ed18c118 random_id:long chat_id:int date:int bytes:bytes file:EncryptedFile
    if (ctor == 0xed18c118) {
        let _ = d.readInt64()  // random_id
        let _ = d.readInt32()  // chat_id
        let _ = d.readInt32()  // date
        let _ = d.readBytes()  // bytes
        // EncryptedFile — skip
        let fileCtor = d.readUInt32()
        if (fileCtor == 0xa8008cd8) {
            // encryptedFile: id, access_hash, size, dc_id, key_fingerprint
            let _ = d.readInt64()
            let _ = d.readInt64()
            let _ = d.readInt64()  // size (long in layer 170+)
            let _ = d.readInt32()
            let _ = d.readInt32()
        }
        // encryptedFileEmpty = 0xc21f497e — no fields
        return
    }
    // encryptedMessageService#23734b06 random_id:long chat_id:int date:int bytes:bytes
    if (ctor == 0x23734b06) {
        let _ = d.readInt64()
        let _ = d.readInt32()
        let _ = d.readInt32()
        let _ = d.readBytes()
        return
    }
}

/**
 * 跳过 Update (极其复杂 — 有 100+ 种类型)
 * 简单策略：读构造器，尝试跳过已知类型，未知则 break
 */
func skipUpdate(d: TLDeserializer): Unit {
    let ctor = d.readUInt32()
    
    // updateNewMessage#1f2b0afd message:Message pts:int pts_count:int
    if (ctor == 0x1f2b0afd) {
        let msg = TLMessage.deserializeBoxed(d)
        let _ = d.readInt32()  // pts
        let _ = d.readInt32()  // pts_count
        return
    }
    
    // updateDeleteMessages#a20db0e5 messages:Vector<int> pts:int pts_count:int
    if (ctor == 0xa20db0e5) {
        let vecCtor = d.readUInt32()
        if (vecCtor == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) {
                let _ = d.readInt32()
            }
        }
        let _ = d.readInt32()  // pts
        let _ = d.readInt32()  // pts_count
        return
    }
    
    // updateReadHistoryInbox#9c974fdf flags:# folder_id:flags.0?int peer:Peer max_id:int still_unread:int pts:int pts_count:int
    if (ctor == 0x9c974fdf) {
        let flags = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readInt32() }  // folder_id
        let _ = PeerResponse.deserializeBoxed(d)  // peer
        let _ = d.readInt32()  // max_id
        let _ = d.readInt32()  // still_unread
        let _ = d.readInt32()  // pts
        let _ = d.readInt32()  // pts_count
        return
    }
    
    // updateReadHistoryOutbox#2f2f21bf peer:Peer max_id:int pts:int pts_count:int
    if (ctor == 0x2f2f21bf) {
        let _ = PeerResponse.deserializeBoxed(d)
        let _ = d.readInt32()
        let _ = d.readInt32()
        let _ = d.readInt32()
        return
    }
    
    // updateEditMessage#e40370a3 message:Message pts:int pts_count:int
    if (ctor == 0xe40370a3) {
        let msg = TLMessage.deserializeBoxed(d)
        let _ = d.readInt32()
        let _ = d.readInt32()
        return
    }
    
    // updatePeerLocated#b4ac292b peers:Vector<PeerLocated> = Update
    if (ctor == 0xb4ac292b) {
        let peersCount = d.readInt32()
        var j: Int32 = 0
        while (j < peersCount) {
            let peerCtor = d.readUInt32()
            if (peerCtor == 0xca461b5d) {
                let _ = PeerResponse.deserializeBoxed(d)
                let _ = d.readInt32()
                let _ = d.readInt32()
            } else if (peerCtor == 0xd0bc34c8) {
                let _ = d.readInt32()
            } else {
                skipBoxedObject(d)
            }
            j = j + 1
        }
        return
    }

    // 其他 update 类型太多，无法全部处理
    // 对于未知类型，我们无法安全跳过（不知道长度）
    // 所以只能 early return — 后续数据可能不完整
    // 实际使用中 new_messages 是最重要的数据，后面的可以容错
    return
}

/**
 * 跳过已读取 constructor 的 Update 的 body（用于 parsePeersNearby 循环中）
 */
func skipUpdateWithConstructor(ctor: UInt32, d: TLDeserializer): Unit {
    if (ctor == 0xb4ac292b) {
        let peersCount = d.readInt32()
        var j: Int32 = 0
        while (j < peersCount) {
            let peerCtor = d.readUInt32()
            if (peerCtor == 0xca461b5d) {
                let _ = PeerResponse.deserializeBoxed(d)
                let _ = d.readInt32()
                let _ = d.readInt32()
            } else if (peerCtor == 0xd0bc34c8) {
                let _ = d.readInt32()
            } else {
                skipBoxedObject(d)
            }
            j = j + 1
        }
        return
    }
    if (ctor == 0x1f2b0afd) {
        let msg = TLMessage.deserializeBoxed(d)
        let _ = d.readInt32()
        let _ = d.readInt32()
        return
    }
    if (ctor == 0xa20db0e5) {
        let vecCtor = d.readUInt32()
        if (vecCtor == TLConstructors.VECTOR) {
            let count = d.readInt32()
            for (_i in 0..Int64(count)) { let _ = d.readInt32() }
        }
        let _ = d.readInt32()
        let _ = d.readInt32()
        return
    }
    if (ctor == 0x9c974fdf) {
        let flags = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readInt32() }
        let _ = PeerResponse.deserializeBoxed(d)
        let _ = d.readInt32()
        let _ = d.readInt32()
        let _ = d.readInt32()
        let _ = d.readInt32()
        return
    }
    if (ctor == 0x2f2f21bf) {
        let _ = PeerResponse.deserializeBoxed(d)
        let _ = d.readInt32()
        let _ = d.readInt32()
        let _ = d.readInt32()
        return
    }
    if (ctor == 0xe40370a3) {
        let msg = TLMessage.deserializeBoxed(d)
        let _ = d.readInt32()
        let _ = d.readInt32()
        return
    }
}

// ==================== Phase S2: messages.ChatFull 响应 ====================

/**
 * 群组/频道完整信息响应
 * 
 * messages.chatFull#e5d7d19c full_chat:ChatFull chats:Vector<Chat> users:Vector<User>
 * 
 * 我们只提取关键的描述性字段，跳过大部分复杂字段
 */
public class ChatFullResponse {
    public var about: String = ""         // 群组/频道描述
    public var membersCount: Int32 = 0    // 成员总数
    public var onlineCount: Int32 = 0     // 在线人数
    public var inviteLink: String = ""    // 永久邀请链接
    public var isChannel: Bool = false    // 是否为频道
    public var linkedChatId: Int64 = 0    // 关联聊天 ID
    public var slowmodeSeconds: Int32 = 0 // 慢速模式秒数
    public var canViewParticipants: Bool = true

    /**
     * 从原始响应 bytes 中解析
     * 外层: messages.chatFull#e5d7d19c
     * 内层: chatFull#c9d31138 或 channelFull#44c054a7 (或其他版本)
     */
    public static func deserialize(data: Array<Byte>): ChatFullResponse {
        var result = ChatFullResponse()
        if (data.size < 8) { return result }
        
        let d = TLDeserializer(data)
        let outerCtor = d.readUInt32()
        
        // messages.chatFull#e5d7d19c
        if (outerCtor != 0xe5d7d19c) {
            // 可能是 RPC error
            if (outerCtor == TLConstructors.RPC_ERROR || outerCtor == 0x2144ca19) {
                return result
            }
            return result
        }
        
        // full_chat: ChatFull (boxed)
        let innerCtor = d.readUInt32()
        
        // chatFull#c9d31138 (基础群组)
        if (innerCtor == 0xc9d31138) {
            result.isChannel = false
            result = parseChatFull(d, result)
            return result
        }
        
        // channelFull — 有多个版本（layer 依赖）
        // channelFull#44c054a7 (layer 185+)
        // channelFull#f2355507 (layer 167+)
        // 我们尝试通用解析关键字段
        result.isChannel = true
        result = parseChannelFull(d, result)
        return result
    }
}

/**
 * 解析 chatFull (基础群组)
 * chatFull#c9d31138 flags:# ... about:string ...
 */
func parseChatFull(d: TLDeserializer, result: ChatFullResponse): ChatFullResponse {
    var r = result
    try {
        let flags = d.readInt32()
        let _ = d.readInt64() // id
        r.about = d.readString() // about
        // participants: ChatParticipants (boxed) — 复杂嵌套，跳过
        // 后续还有 chat_photo, notify_settings 等
        // 我们只取 about，其他需要时再扩展
    } catch (_: Exception) {
        // 解析失败容错
    }
    return r
}

/**
 * 解析 channelFull (频道/超级群)
 * 有非常多字段，我们只提取关键信息
 * 
 * channelFull flags:# can_view_participants:flags.3?true ...
 *   id:long about:string 
 *   participants_count:flags.0?int 
 *   admins_count:flags.1?int
 *   ...
 */
func parseChannelFull(d: TLDeserializer, result: ChatFullResponse): ChatFullResponse {
    var r = result
    try {
        let flags = d.readInt32()
        r.canViewParticipants = (flags & 8) != 0  // bit 3
        // flags2 (some versions have extra flags)
        let flags2Check = d.readInt32()
        // id
        let _ = d.readInt64()
        // about
        r.about = d.readString()
        // participants_count (flags.0)
        if ((flags & 1) != 0) { r.membersCount = d.readInt32() }
        // admins_count (flags.1)
        if ((flags & 2) != 0) { let _ = d.readInt32() }
        // kicked_count (flags.2)
        if ((flags & 4) != 0) { let _ = d.readInt32() }
        // banned_count (flags.13)
        if ((flags & 8192) != 0) { let _ = d.readInt32() }
        // online_count (flags.24)
        if ((flags & 16777216) != 0) { r.onlineCount = d.readInt32() }
        // 后续还有 read_inbox_max_id, read_outbox_max_id, unread_count, ...
        // 不继续解析避免偏移错误
    } catch (_: Exception) {
        // 解析失败容错
    }
    return r
}

// ==================== Phase P4-1: 2FA Password Response ====================

/**
 * account.password#957b50fb 响应
 * 
 * 包含 SRP 参数用于 2FA 密码验证
 */
public class AccountPasswordResponse {
    public var hasPassword: Bool = false
    public var hasRecovery: Bool = false
    public var hasSecureValues: Bool = false
    public var hint: String = ""
    public var emailUnconfirmedPattern: String = ""
    public var srpId: Int64 = 0
    public var srpB: Array<Byte> = Array<Byte>(0, repeat: 0)
    // current_algo fields (passwordKdfAlgoSHA256SHA256PBKDF2HMACSHA512iter100000SHA256ModPow)
    public var algoSalt1: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var algoSalt2: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var algoG: Int32 = 0
    public var algoP: Array<Byte> = Array<Byte>(0, repeat: 0)

    /**
     * account.password#957b50fb
     * flags:# has_recovery:flags.0?true has_secure_values:flags.1?true has_password:flags.2?true
     * current_algo:flags.2?PasswordKdfAlgo srp_B:flags.2?bytes srp_id:flags.2?long
     * hint:flags.3?string email_unconfirmed_pattern:flags.4?string
     * new_algo:PasswordKdfAlgo new_secure_algo:SecurePasswordKdfAlgo secure_random:bytes
     * pending_reset_date:flags.5?int login_email_pattern:flags.6?string
     */
    public static func deserialize(data: Array<Byte>): AccountPasswordResponse {
        let r = AccountPasswordResponse()
        let d = TLDeserializer(data)
        
        try {
            let constructor = d.readUInt32()
            Hilog.info(0, "CjTelegram", "[AccountPassword] constructor: 0x${toHex32(constructor)}")
            
            if (constructor != 0x957b50fb) {
                Hilog.info(0, "CjTelegram", "[AccountPassword] Unexpected constructor")
                return r
            }
            
            let flags = d.readInt32()
            r.hasRecovery = (flags & 1) != 0      // bit 0
            r.hasSecureValues = (flags & 2) != 0   // bit 1
            r.hasPassword = (flags & 4) != 0       // bit 2
            
            Hilog.info(0, "CjTelegram", "[AccountPassword] hasPassword: ${r.hasPassword}, hasRecovery: ${r.hasRecovery}")
            
            // current_algo (flags.2)
            if (r.hasPassword) {
                let algoConstructor = d.readUInt32()
                Hilog.info(0, "CjTelegram", "[AccountPassword] algo constructor: 0x${toHex32(algoConstructor)}")
                
                if (algoConstructor == 0x3a912d4a) {
                    // passwordKdfAlgoSHA256SHA256PBKDF2HMACSHA512iter100000SHA256ModPow
                    r.algoSalt1 = d.readBytes()
                    r.algoSalt2 = d.readBytes()
                    r.algoG = d.readInt32()
                    r.algoP = d.readBytes()
                    Hilog.info(0, "CjTelegram", "[AccountPassword] SRP algo: salt1=${r.algoSalt1.size}B, salt2=${r.algoSalt2.size}B, g=${r.algoG}, p=${r.algoP.size}B")
                }
                
                // srp_B (flags.2)
                r.srpB = d.readBytes()
                // srp_id (flags.2)
                r.srpId = d.readInt64()
                Hilog.info(0, "CjTelegram", "[AccountPassword] srpB=${r.srpB.size}B, srpId=${r.srpId}")
            }
            
            // hint (flags.3)
            if ((flags & 8) != 0) {
                r.hint = d.readString()
                Hilog.info(0, "CjTelegram", "[AccountPassword] hint: ${r.hint}")
            }
            
            // email_unconfirmed_pattern (flags.4)
            if ((flags & 16) != 0) {
                r.emailUnconfirmedPattern = d.readString()
            }
            
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[AccountPassword] Parse error: ${e}")
        }
        
        return r
    }
}

/**
 * account.ResetPasswordResult 响应
 * resetPasswordOk#e926d63e | resetPasswordRequestedWait#e9effc7d until_date:int | resetPasswordFailedWait#e3779861 retry_date:int
 */
public class AccountResetPasswordResponse {
    public var kind: String = "unknown"  // "ok" | "requestedWait" | "failedWait"
    public var untilDate: Int32 = 0
    public var retryDate: Int32 = 0

    public static func deserialize(data: Array<Byte>): AccountResetPasswordResponse {
        let r = AccountResetPasswordResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor == 0xe926d63e) {
            r.kind = "ok"
        } else if (constructor == 0xe9effc7d) {
            r.kind = "requestedWait"
            r.untilDate = d.readInt32()
        } else if (constructor == 0xe3779861) {
            r.kind = "failedWait"
            r.retryDate = d.readInt32()
        }
        return r
    }
}

/**
 * auth.LoginToken 响应 (QR code login)
 * auth.loginToken#629f1980 expires:int token:bytes
 * auth.loginTokenMigrateTo#68e9916 dc_id:int token:bytes
 * auth.loginTokenSuccess#390d5c5e authorization:auth.Authorization
 */
public class AuthLoginTokenResponse {
    public var kind: String = "unknown"  // "token" | "migrateTo" | "success"
    public var expires: Int32 = 0
    public var token: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var dcId: Int32 = 0
    public var authorization: Option<UserResponse> = None

    public static func deserialize(data: Array<Byte>): AuthLoginTokenResponse {
        let r = AuthLoginTokenResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()

        if (constructor == 0x629f1980) {
            r.kind = "token"
            r.expires = d.readInt32()
            r.token = d.readBytes()
        } else if (constructor == 0x068e9916) {
            r.kind = "migrateTo"
            r.dcId = d.readInt32()
            r.token = d.readBytes()
        } else if (constructor == 0x390d5c5e) {
            r.kind = "success"
            r.authorization = Some(UserResponse.deserializeBoxed(d))
        }
        return r
    }
}

/**
 * account.TmpPassword 响应
 * account.tmpPassword#db64fd34 tmp_password:bytes valid_until:int
 */
public class AccountTmpPasswordResponse {
    public var tmpPassword: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var validUntil: Int32 = 0

    public static func deserialize(data: Array<Byte>): AccountTmpPasswordResponse {
        let r = AccountTmpPasswordResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor == 0xdb64fd34) {
            r.tmpPassword = d.readBytes()
            r.validUntil = d.readInt32()
        }
        return r
    }
}

func toHex32(v: UInt32): String {
    let hexChars = "0123456789abcdef"
    let hexRunes = hexChars.toRuneArray()
    var result = ""
    var remaining = v
    for (_i in 0..8) {
        let nibble = Int64((remaining >> 28) & 0xF)
        result = result + hexRunes[nibble].toString()
        remaining = remaining << 4
    }
    return result
}

// ==================== Phase P4-3: contacts.blocked 响应 ====================

/**
 * 屏蔽用户条目
 */
public class BlockedPeerEntry {
    public var peerId: Int64 = 0
    public var date: Int32 = 0
}

/**
 * contacts.blocked / contacts.blockedSlice 响应
 * 
 * contacts.blocked#0ade40ac blocked:Vector<PeerBlocked> chats:Vector<Chat> users:Vector<User>
 * contacts.blockedSlice#e1664194 count:int blocked:Vector<PeerBlocked> chats:Vector<Chat> users:Vector<User>
 * 
 * PeerBlocked#e8fd8014 peer_id:Peer date:int
 */
public class ContactsBlockedResponse {
    public var count: Int32 = 0
    public var blocked: ArrayList<BlockedPeerEntry> = ArrayList<BlockedPeerEntry>()
    public var users: ArrayList<UserResponse> = ArrayList<UserResponse>()

    public static func deserialize(data: Array<Byte>): ContactsBlockedResponse {
        let r = ContactsBlockedResponse()
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()

        // contacts.blocked#0ade40ac
        // contacts.blockedSlice#e1664194
        let isSlice = (constructor == 0xe1664194)
        if (constructor != 0x0ade40ac && constructor != 0xe1664194) {
            Hilog.info(0, "CjTelegram", "[BlockedResponse] Unknown constructor: ${constructor}")
            return r
        }

        if (isSlice) {
            r.count = d.readInt32()
            Hilog.info(0, "CjTelegram", "[BlockedResponse] blockedSlice, total count = ${r.count}")
        }

        // blocked: Vector<PeerBlocked>
        let blockedVec = d.readUInt32()
        if (blockedVec == TLConstructors.VECTOR) {
            let blockedCount = d.readInt32()
            Hilog.info(0, "CjTelegram", "[BlockedResponse] Parsing ${blockedCount} blocked entries")
            for (_i in 0..Int64(blockedCount)) {
                let entry = BlockedPeerEntry()
                let peerBlockedCtor = d.readUInt32()
                // peerBlocked#e8fd8014 peer_id:Peer date:int
                if (peerBlockedCtor == 0xe8fd8014) {
                    // Peer: peerUser#59511722 user_id:long
                    //        peerChat#36c6019a chat_id:long
                    //        peerChannel#a2a5371e channel_id:long
                    let peerCtor = d.readUInt32()
                    let peerId = d.readInt64()
                    entry.peerId = peerId
                    entry.date = d.readInt32()
                    r.blocked.add(entry)
                }
            }
        }

        // chats: Vector<Chat> — skip
        let chatsVec = d.readUInt32()
        if (chatsVec == TLConstructors.VECTOR) {
            let chatsCount = d.readInt32()
            for (_i in 0..Int64(chatsCount)) {
                try {
                    let _ = ChatResponse.deserializeBoxed(d)
                } catch (_e: Exception) {
                    break
                }
            }
        }

        // users: Vector<User>
        let usersVec = d.readUInt32()
        if (usersVec == TLConstructors.VECTOR) {
            let usersCount = d.readInt32()
            Hilog.info(0, "CjTelegram", "[BlockedResponse] Parsing ${usersCount} users")
            for (_i in 0..Int64(usersCount)) {
                try {
                    r.users.add(UserResponse.deserializeBoxed(d))
                } catch (e: Exception) {
                    Hilog.info(0, "CjTelegram", "[BlockedResponse] Error parsing user: ${e}")
                    break
                }
            }
        }

        if (!isSlice) {
            r.count = Int32(r.blocked.size)
        }

        Hilog.info(0, "CjTelegram", "[BlockedResponse] Done: ${r.blocked.size} blocked, ${r.users.size} users")
        return r
    }
}

// ==================== help.TermsOfServiceUpdate (TelegramEngine.AccountData) ====================

/**
 * help.getTermsOfServiceUpdate response
 * termsOfServiceUpdateEmpty#e3309f7f expires:int
 * termsOfServiceUpdate#28ecf961 expires:int terms_of_service:help.TermsOfService
 * help.TermsOfService: termsOfService#780a0310 flags:# id:DataJSON text:string entities:Vector<MessageEntity> min_age_confirm:flags.0?int
 */
public class HelpTermsOfServiceUpdateResponse {
    public var hasUpdate: Bool = false
    public var expires: Int32 = 0
    public var termsId: String = ""
    public var text: String = ""

    public static func deserialize(data: Array<Byte>): HelpTermsOfServiceUpdateResponse {
        let r = HelpTermsOfServiceUpdateResponse()
        if (data.size < 8) { return r }
        let d = TLDeserializer(data)
        let constructor = d.readUInt32()
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            return r
        }
        if (constructor == 0xe3309f7f) {
            r.expires = d.readInt32()
            return r
        }
        if (constructor == 0x28ecf961) {
            r.hasUpdate = true
            r.expires = d.readInt32()
            let tosCtor = d.readUInt32()
            if (tosCtor == 0x780a0310) {
                let flags = d.readInt32()
                let dataJsonCtor = d.readUInt32()
                if (dataJsonCtor == 0x7d748d04) {
                    r.termsId = d.readString()
                }
                r.text = d.readString()
                skipMessageEntitiesVector(d)
                if ((flags & 1) != 0) { let _ = d.readInt32() }
            }
        }
        return r
    }
}

// ==================== help.DeepLinkInfo ====================

/**
 * help.DeepLinkInfo 解析结果
 * deepLinkInfo#6a4ee832 flags:# message:string entities:flags.1?Vector<MessageEntity> update_app:flags.2?true = help.DeepLinkInfo
 * deepLinkInfoEmpty#de66adb3 = help.DeepLinkInfo
 */
public class DeepLinkInfoResponse {
    public var message: String = ""
    public var updateApp: Bool = false

    public static func deserialize(data: Array<Byte>): Option<DeepLinkInfoResponse> {
        if (data.size < 4) { return None }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == 0xde66adb3) {
            return None
        }
        if (ctor == 0x6a4ee832) {
            let r = DeepLinkInfoResponse()
            let flags = d.readInt32()
            r.message = d.readString()
            if ((flags & 2) != 0) {
                skipMessageEntitiesVector(d)
            }
            r.updateApp = (flags & 4) != 0
            return Some(r)
        }
        return None
    }
}

// ==================== help.PromoData (help.getPromoData) ====================

/**
 * help.getPromoData 响应
 * help.promoDataEmpty#98f6ac75 expires:int | help.promoData#08a4d87a flags:# ...
 */
public class HelpPromoDataResponse {
    public var pendingSuggestions: ArrayList<String> = ArrayList<String>()
    public var dismissedSuggestions: ArrayList<String> = ArrayList<String>()

    public static func deserialize(data: Array<Byte>): HelpPromoDataResponse {
        let r = HelpPromoDataResponse()
        if (data.size < 4) { return r }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
            let _ = d.readInt32()
            let _ = d.readString()
            return r
        }
        if (ctor == 0x98f6ac75) {
            let _ = d.readInt32()  // expires
            return r
        }
        if (ctor == 0x08a4d87a) {
            let flags = d.readInt32()
            if ((flags & 1) != 0) { let _ = d.readUInt32() }  // proxy
            let _ = d.readInt32()  // expires
            if ((flags & 8) != 0) { skipInputPeer(d) }  // peer
            if ((flags & 2) != 0) { let _ = d.readString() }  // psa_type
            if ((flags & 4) != 0) { let _ = d.readString() }  // psa_message
            readVectorOfStrings(d, r.pendingSuggestions)
            readVectorOfStrings(d, r.dismissedSuggestions)
            if ((flags & 16) != 0) { skipPendingSuggestion(d) }  // custom_pending_suggestion
            skipVector(d)   // chats
            skipVector(d)   // users
        }
        return r
    }
}

func readVectorOfStrings(d: TLDeserializer, out: ArrayList<String>): Unit {
    let vecCtor = d.readUInt32()
    if (vecCtor != TLConstructors.VECTOR) { return }
    let count = d.readInt32()
    for (_i in 0..Int64(count)) {
        out.add(d.readString())
    }
}

func skipPendingSuggestion(d: TLDeserializer): Unit {
    let ctor = d.readUInt32()
    if (ctor == 0xcd0c5832) {
        let _ = d.readString()  // type
        let _ = d.readString()  // text
        skipVectorOfMessageEntity(d)
    }
}

// ==================== help.AppUpdate (help.getAppUpdate) ====================

/**
 * help.getAppUpdate 响应
 * help.appUpdate#ccbbce30 flags:# can_not_skip:flags.0?true id:int version:string text:string entities:Vector<MessageEntity> document:flags.1?Document url:flags.2?string sticker:flags.3?Document
 * help.noAppUpdate#c45a6536
 */
public class HelpAppUpdateResponse {
    public var hasUpdate: Bool = false
    public var version: String = ""
    public var text: String = ""
    public var url: String = ""
    public var blocking: Bool = false

    public static func deserialize(data: Array<Byte>): HelpAppUpdateResponse {
        let r = HelpAppUpdateResponse()
        if (data.size < 4) { return r }
        let d = TLDeserializer(data)
        let ctor = d.readUInt32()
        if (ctor == 0xc45a6536) {
            return r
        }
        if (ctor == 0xccbbce30) {
            r.hasUpdate = true
            let flags = d.readInt32()
            r.blocking = (flags & 1) != 0
            let _ = d.readInt32()
            r.version = d.readString()
            r.text = d.readString()
            skipMessageEntitiesVector(d)
            if ((flags & 4) != 0) {
                r.url = d.readString()
            }
        }
        return r
    }
}

// ==================== Phase TEPNB: Peers Nearby (contacts.getLocated) ====================

/**
 * 附近单个用户/群组条目
 */
public class PeerNearbyEntry {
    public var displayName: String = ""
    public var peerId: Int64 = 0
    public var peerType: String = "user"
    public var distance: Int32 = 0
    public var expires: Int32 = 0
}

/**
 * contacts.getLocated 解析结果
 */
public class PeersNearbyResult {
    public var nearbyUsers: ArrayList<PeerNearbyEntry> = ArrayList<PeerNearbyEntry>()
    public var nearbyGroups: ArrayList<PeerNearbyEntry> = ArrayList<PeerNearbyEntry>()
    public var nearbyChannels: ArrayList<PeerNearbyEntry> = ArrayList<PeerNearbyEntry>()
    public var selfExpires: Int32 = 0
}

/**
 * 解析 contacts.getLocated 返回的 Updates，提取 updatePeerLocated
 */
public func parsePeersNearbyFull(data: Array<Byte>): PeersNearbyResult {
    let r = PeersNearbyResult()
    if (data.size < 8) { return r }
    let d = TLDeserializer(data)
    let ctor = d.readUInt32()
    if (ctor == 0x74ae4240) {
        let flags = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readInt32() }
        if ((flags & 2) != 0) { let _ = d.readInt32() }
        if ((flags & 4) != 0) { let _ = d.readInt32() }
        if ((flags & 8) != 0) { let _ = d.readInt32() }
        let updatesCount = d.readInt32()
        var i: Int32 = 0
        while (i < updatesCount) {
            let updateCtor = d.readUInt32()
            if (updateCtor == 0xb4ac292b) {
                let peersCount = d.readInt32()
                var j: Int32 = 0
                while (j < peersCount) {
                    let peerCtor = d.readUInt32()
                    if (peerCtor == 0xca461b5d) {
                        let entry = PeerNearbyEntry()
                        let _ = PeerResponse.deserializeBoxed(d)
                        entry.expires = d.readInt32()
                        entry.distance = d.readInt32()
                        entry.displayName = "User"
                        r.nearbyUsers.add(entry)
                    } else if (peerCtor == 0xd0bc34c8) {
                        r.selfExpires = d.readInt32()
                    } else {
                        skipBoxedObject(d)
                    }
                    j = j + 1
                }
            } else {
                skipUpdateWithConstructor(updateCtor, d)
            }
            i = i + 1
        }
    }
    return r
}

/**
 * 解析 Updates 中 updatePeerLocated 的 peers 数量（不含 peerSelfLocated）
 */
public func parseUpdatesPeersNearbyCount(data: Array<Byte>): Int32 {
    var count: Int32 = 0
    if (data.size < 8) { return 0 }
    let d = TLDeserializer(data)
    let ctor = d.readUInt32()
    if (ctor == 0x74ae4240) {
        let flags = d.readInt32()
        if ((flags & 1) != 0) { let _ = d.readInt32() }
        if ((flags & 2) != 0) { let _ = d.readInt32() }
        if ((flags & 4) != 0) { let _ = d.readInt32() }
        if ((flags & 8) != 0) { let _ = d.readInt32() }
        let updatesCount = d.readInt32()
        var i: Int32 = 0
        while (i < updatesCount) {
            let updateCtor = d.readUInt32()
            if (updateCtor == 0xb4ac292b) {
                let peersCount = d.readInt32()
                var j: Int32 = 0
                while (j < peersCount) {
                    let peerCtor = d.readUInt32()
                    if (peerCtor == 0xca461b5d) {
                        count = count + 1
                        let _ = PeerResponse.deserializeBoxed(d)
                        let _ = d.readInt32()
                        let _ = d.readInt32()
                    } else if (peerCtor == 0xd0bc34c8) {
                        let _ = d.readInt32()
                    } else {
                        skipBoxedObject(d)
                    }
                    j = j + 1
                }
            } else {
                skipUpdateWithConstructor(updateCtor, d)
            }
            i = i + 1
        }
    }
    return count
}
