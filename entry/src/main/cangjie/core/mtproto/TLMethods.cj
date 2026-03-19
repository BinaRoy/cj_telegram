package ohos_app_cangjie_entry.core.mtproto

import std.collection.ArrayList

/**
 * TL API 方法定义
 * 
 * 对应 TelegramHarmony 的 TLMethods.ets
 * 每个类继承 TLObject，实现 getConstructorId() 和 serialize()
 */

// ==================== 连接初始化 ====================

public class InitConnection <: TLObject {
    public var apiId: Int32 = Int32(MTProtoConfig.getApiId())
    public var deviceModel: String = MTProtoConfig.DEVICE_MODEL
    public var systemVersion: String = MTProtoConfig.SYSTEM_VERSION
    public var appVersion: String = MTProtoConfig.APP_VERSION
    public var systemLangCode: String = MTProtoConfig.SYSTEM_LANG_CODE
    public var langPack: String = MTProtoConfig.LANG_PACK
    public var langCode: String = MTProtoConfig.LANG_CODE
    public var query: Array<Byte> = Array<Byte>(0, repeat: 0)

    public func getConstructorId(): UInt32 { return 0xc1cd5ea9 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0) // flags
        serializer.writeInt32(this.apiId)
        serializer.writeString(this.deviceModel)
        serializer.writeString(this.systemVersion)
        serializer.writeString(this.appVersion)
        serializer.writeString(this.systemLangCode)
        serializer.writeString(this.langPack)
        serializer.writeString(this.langCode)
        serializer.writeRawBytes(this.query)
    }
}

public class InvokeWithLayer <: TLObject {
    public var layer: Int32 = MTProtoConfig.LAYER
    public var query: Array<Byte> = Array<Byte>(0, repeat: 0)

    public func getConstructorId(): UInt32 { return 0xda9b0d0d }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(this.layer)
        serializer.writeRawBytes(this.query)
    }
}

// ==================== 系统方法 ====================

public class HelpGetConfig <: TLObject {
    public func getConstructorId(): UInt32 { return 0xc4f9186b }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * help.getDeepLinkInfo#3fedc75f path:string = help.DeepLinkInfo
 */
public class HelpGetDeepLinkInfo <: TLObject {
    public var path: String = ""

    public func getConstructorId(): UInt32 { return 0x3fedc75f }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.path)
    }
}

/**
 * help.getPremiumPromo#b81b93d4 = help.PremiumPromo
 * 获取 Premium 推广信息（功能列表、价格、视频）
 */
public class HelpGetPremiumPromo <: TLObject {
    public func getConstructorId(): UInt32 { return 0xb81b93d4 }
    public func serialize(serializer: TLSerializer) {}
}

public class TLPing <: TLObject {
    public var pingId: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x7abe77ec }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.pingId)
    }
}

public class UpdatesGetState <: TLObject {
    public func getConstructorId(): UInt32 { return 0xedd4882a }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * updates.getDifference — 获取自指定状态以来的所有更新
 * Constructor: 0x19c2f763 (layer 170+)
 * flags: # pts_total_limit:flags.0?int
 * pts: int
 * date: int  
 * qts: int
 */
public class UpdatesGetDifference <: TLObject {
    public var pts: Int32 = 0
    public var date: Int32 = 0
    public var qts: Int32 = 0

    public func getConstructorId(): UInt32 { return 0x19c2f763 }

    public func serialize(serializer: TLSerializer) {
        let flags: Int32 = 0  // no pts_total_limit
        serializer.writeInt32(flags)
        serializer.writeInt32(this.pts)
        serializer.writeInt32(this.date)
        serializer.writeInt32(this.qts)
    }
}

// ==================== 认证方法 ====================

public class CodeSettings <: TLObject {
    public var allowFlashcall: Bool = false
    public var currentNumber: Bool = false
    public var allowAppHash: Bool = false

    public func getConstructorId(): UInt32 { return 0xad253d78 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.allowFlashcall) { flags = flags | 1 }
        if (this.currentNumber) { flags = flags | 2 }
        if (this.allowAppHash) { flags = flags | 16 }
        serializer.writeInt32(flags)
    }
}

public class AuthSendCode <: TLObject {
    public var phoneNumber: String = ""
    public var apiId: Int32 = Int32(MTProtoConfig.getApiId())
    public var apiHash: String = MTProtoConfig.getApiHash()
    public var settings: CodeSettings = CodeSettings()

    public func getConstructorId(): UInt32 { return 0xa677244f }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.phoneNumber)
        serializer.writeInt32(this.apiId)
        serializer.writeString(this.apiHash)
        // Boxed: write constructor ID + fields
        serializer.writeUInt32(this.settings.getConstructorId())
        this.settings.serialize(serializer)
    }
}

public class AuthSignIn <: TLObject {
    public var phoneNumber: String = ""
    public var phoneCodeHash: String = ""
    public var phoneCode: String = ""

    public func getConstructorId(): UInt32 { return 0x8d52a951 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.phoneCode.size > 0) { flags = flags | 1 }
        serializer.writeInt32(flags)
        serializer.writeString(this.phoneNumber)
        serializer.writeString(this.phoneCodeHash)
        if (this.phoneCode.size > 0) {
            serializer.writeString(this.phoneCode)
        }
    }
}

public class AuthSignUp <: TLObject {
    public var phoneNumber: String = ""
    public var phoneCodeHash: String = ""
    public var firstName: String = ""
    public var lastName: String = ""

    public func getConstructorId(): UInt32 { return 0xaac7b717 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0) // flags
        serializer.writeString(this.phoneNumber)
        serializer.writeString(this.phoneCodeHash)
        serializer.writeString(this.firstName)
        serializer.writeString(this.lastName)
    }
}

public class AuthLogOut <: TLObject {
    public func getConstructorId(): UInt32 { return 0x3e72ba19 }
    public func serialize(serializer: TLSerializer) {}
}

public class AuthExportAuthorization <: TLObject {
    public var dcId: Int32 = 0

    public func getConstructorId(): UInt32 { return 0xe5bfffcd }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(this.dcId)
    }
}

public class AuthImportAuthorization <: TLObject {
    public var id: Int64 = 0
    public var bytes: Array<Byte> = Array<Byte>(0, repeat: 0)

    public func getConstructorId(): UInt32 { return 0xa57a7dad }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.id)
        serializer.writeBytes(this.bytes)
    }
}

public class AuthResendCode <: TLObject {
    public var phoneNumber: String = ""
    public var phoneCodeHash: String = ""

    public func getConstructorId(): UInt32 { return 0x3ef1a9bf }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.phoneNumber)
        serializer.writeString(this.phoneCodeHash)
    }
}

// ==================== Auth Transfer (QR Login) — Layer 108+ ====================

/**
 * auth.exportLoginToken#b7e085fe api_id:int api_hash:string except_ids:Vector<long> = auth.LoginToken
 * Generate login token for QR code login
 */
public class AuthExportLoginToken <: TLObject {
    public var apiId: Int32 = Int32(MTProtoConfig.getApiId())
    public var apiHash: String = MTProtoConfig.getApiHash()
    public var exceptIds: ArrayList<Int64> = ArrayList<Int64>()

    public func getConstructorId(): UInt32 { return 0xb7e085fe }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(this.apiId)
        serializer.writeString(this.apiHash)
        // Vector<long>
        serializer.writeUInt32(TLConstructors.VECTOR)
        serializer.writeInt32(Int32(this.exceptIds.size))
        for (id in this.exceptIds) {
            serializer.writeInt64(id)
        }
    }
}

/**
 * auth.importLoginToken#95ac5ce4 token:bytes = auth.LoginToken
 * Login using redirected login token (DC mismatch during QR login)
 */
public class AuthImportLoginToken <: TLObject {
    public var token: Array<Byte> = Array<Byte>(0, repeat: 0)

    public func getConstructorId(): UInt32 { return 0x95ac5ce4 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeBytes(this.token)
    }
}

// ==================== Account Password Reset / Recovery ====================

/**
 * account.declinePasswordReset#4c9409f6 = Bool
 */
public class AccountDeclinePasswordReset <: TLObject {
    public func getConstructorId(): UInt32 { return 0x4c9409f6 }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * account.confirmPasswordEmail#8fdf1920 code:string = Bool
 */
public class AccountConfirmPasswordEmail <: TLObject {
    public var code: String = ""

    public func getConstructorId(): UInt32 { return 0x8fdf1920 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.code)
    }
}

/**
 * account.resendPasswordEmail#7a7f2a15 = Bool
 * Resend code to verify 2FA recovery email
 */
public class AccountResendPasswordEmail <: TLObject {
    public func getConstructorId(): UInt32 { return 0x7a7f2a15 }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * account.getTmpPassword#449e0b51 password:InputCheckPasswordSRP period:int = account.TmpPassword
 * Get temporary payment password (period in seconds, 60–86400)
 */
public class AccountGetTmpPassword <: TLObject {
    public var password: InputCheckPasswordSRP = InputCheckPasswordSRP()
    public var period: Int32 = 86400

    public func getConstructorId(): UInt32 { return 0x449e0b51 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(this.password.getConstructorId())
        this.password.serialize(serializer)
        serializer.writeInt32(this.period)
    }
}

// ==================== MessagesFilter 类型 ====================

public class InputMessagesFilterEmpty <: TLObject {
    public func getConstructorId(): UInt32 { return 0x57e2f66c }
    public func serialize(serializer: TLSerializer) {}
}

public class InputMessagesFilterPhotos <: TLObject {
    public func getConstructorId(): UInt32 { return 0x9609a51c }
    public func serialize(serializer: TLSerializer) {}
}

public class InputMessagesFilterVideo <: TLObject {
    public func getConstructorId(): UInt32 { return 0x9fc00e65 }
    public func serialize(serializer: TLSerializer) {}
}

public class InputMessagesFilterDocument <: TLObject {
    public func getConstructorId(): UInt32 { return 0x9eddf188 }
    public func serialize(serializer: TLSerializer) {}
}

public class InputMessagesFilterUrl <: TLObject {
    public func getConstructorId(): UInt32 { return 0x7ef0dd87 }
    public func serialize(serializer: TLSerializer) {}
}

public class InputMessagesFilterVoice <: TLObject {
    public func getConstructorId(): UInt32 { return 0x50f5c392 }
    public func serialize(serializer: TLSerializer) {}
}

public class InputMessagesFilterMusic <: TLObject {
    public func getConstructorId(): UInt32 { return 0x3751b49e }
    public func serialize(serializer: TLSerializer) {}
}

public class InputMessagesFilterPhoneCalls <: TLObject {
    public var missed: Bool = false

    public func getConstructorId(): UInt32 { return 0x80c99768 }
    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.missed) { flags = flags | 1 }
        serializer.writeInt32(flags)
    }
}

// ==================== InputPeer 类型 ====================

public class InputPeerEmpty <: TLObject {
    public func getConstructorId(): UInt32 { return 0x7f3b18ea }
    public func serialize(serializer: TLSerializer) {}
}

public class InputPeerSelf <: TLObject {
    public func getConstructorId(): UInt32 { return 0x7da07ec9 }
    public func serialize(serializer: TLSerializer) {}
}

public class InputPeerUser <: TLObject {
    public var userId: Int64 = 0
    public var accessHash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0xDDE8A54C }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.userId)
        serializer.writeInt64(this.accessHash)
    }
}

/**
 * inputUser#f21158c6 user_id:long access_hash:long = InputUser;
 * 注意: 与 InputPeerUser 不同！contacts.addContact 等 API 需要 InputUser
 */
public class InputUser <: TLObject {
    public var userId: Int64 = 0
    public var accessHash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0xf21158c6 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.userId)
        serializer.writeInt64(this.accessHash)
    }
}

public class InputPeerChat <: TLObject {
    public var chatId: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x35a95cb9 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.chatId)
    }
}

public class InputPeerChannel <: TLObject {
    public var channelId: Int64 = 0
    public var accessHash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x27bcbbfc }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.channelId)
        serializer.writeInt64(this.accessHash)
    }
}

// ==================== 消息方法 ====================

public class MessagesGetDialogs <: TLObject {
    public var excludePinned: Bool = false
    public var folderId: Int32 = 0
    public var offsetDate: Int32 = 0
    public var offsetId: Int32 = 0
    public var offsetPeer: TLObject = InputPeerEmpty()
    public var limit: Int32 = 20
    public var hash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0xa0f4cb4f }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.excludePinned) { flags = flags | 1 }
        if (this.folderId != 0) { flags = flags | 2 }
        serializer.writeInt32(flags)
        if (this.folderId != 0) {
            serializer.writeInt32(this.folderId)
        }
        serializer.writeInt32(this.offsetDate)
        serializer.writeInt32(this.offsetId)
        serializer.writeRawBytes(this.offsetPeer.toBytes())
        serializer.writeInt32(this.limit)
        serializer.writeInt64(this.hash)
    }
}

public class MessagesSendMessage <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var message: String = ""
    public var randomId: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x545cd15a }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0) // flags (no optional fields)
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeString(this.message)
        serializer.writeInt64(this.randomId)
    }
}

public class MessagesGetDialogFilters <: TLObject {
    public func getConstructorId(): UInt32 { return 0xefd48c89 }

    public func serialize(serializer: TLSerializer) {
    }
}

public class MessagesGetHistory <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var offsetId: Int32 = 0
    public var offsetDate: Int32 = 0
    public var addOffset: Int32 = 0
    public var limit: Int32 = 20
    public var maxId: Int32 = 0
    public var minId: Int32 = 0
    public var hash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x4423e6c5 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeInt32(this.offsetId)
        serializer.writeInt32(this.offsetDate)
        serializer.writeInt32(this.addOffset)
        serializer.writeInt32(this.limit)
        serializer.writeInt32(this.maxId)
        serializer.writeInt32(this.minId)
        serializer.writeInt64(this.hash)
    }
}

// ==================== 联系人方法 ====================

public class ContactsGetContacts <: TLObject {
    public var hash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x5dd69e12 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.hash)
    }
}

public class ContactsResolveUsername <: TLObject {
    public var username: String = ""

    public func getConstructorId(): UInt32 { return 0xf93ccba3 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.username)
    }
}

// ==================== 联系人导入方法 ====================

/**
 * inputPhoneContact — 用于 contacts.importContacts 的联系人条目
 */
public class InputPhoneContact <: TLObject {
    public var clientId: Int64 = 0
    public var phone: String = ""
    public var firstName: String = ""
    public var lastName: String = ""

    public func getConstructorId(): UInt32 { return 0xf392b7f4 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.clientId)
        serializer.writeString(this.phone)
        serializer.writeString(this.firstName)
        serializer.writeString(this.lastName)
    }
}

/**
 * contacts.importContacts — 通过手机号导入联系人
 * 返回 contacts.importedContacts
 */
public class ContactsImportContacts <: TLObject {
    public var contacts: ArrayList<InputPhoneContact> = ArrayList<InputPhoneContact>()

    public func getConstructorId(): UInt32 { return 0x2c800be5 }

    public func serialize(serializer: TLSerializer) {
        // Vector<InputPhoneContact>
        serializer.writeUInt32(0x1cb5c415)  // vector constructor
        serializer.writeInt32(Int32(this.contacts.size))
        for (c in this.contacts) {
            serializer.writeUInt32(c.getConstructorId())
            c.serialize(serializer)
        }
    }
}

// ==================== Phase B: 联系人高级方法 ====================

/**
 * contacts.search — 搜索联系人/用户
 */
public class ContactsSearch <: TLObject {
    public var q: String = ""
    public var limit: Int32 = 20

    public func getConstructorId(): UInt32 { return 0x11f812d8 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.q)
        serializer.writeInt32(this.limit)
    }
}

/**
 * contacts.addContact — 添加联系人
 */
public class ContactsAddContact <: TLObject {
    public var id: TLObject = InputPeerEmpty()  // InputUser
    public var firstName: String = ""
    public var lastName: String = ""
    public var phone: String = ""

    public func getConstructorId(): UInt32 { return 0xe8f463d0 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0)  // flags
        serializer.writeRawBytes(this.id.toBytes())
        serializer.writeString(this.firstName)
        serializer.writeString(this.lastName)
        serializer.writeString(this.phone)
    }
}

/**
 * contacts.deleteContacts — 删除联系人
 */
public class ContactsDeleteContacts <: TLObject {
    public var idList: ArrayList<TLObject> = ArrayList<TLObject>()  // Vector<InputUser>

    public func getConstructorId(): UInt32 { return 0x096a0e00 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0x1cb5c415)  // vector
        serializer.writeInt32(Int32(this.idList.size))
        for (id in this.idList) {
            serializer.writeRawBytes(id.toBytes())
        }
    }
}

/**
 * messages.createChat — 创建群组
 */
public class MessagesCreateChat <: TLObject {
    public var users: ArrayList<TLObject> = ArrayList<TLObject>()  // Vector<InputUser>
    public var title: String = ""

    public func getConstructorId(): UInt32 { return 0x0034a818 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0)  // flags
        // users: Vector<InputUser>
        serializer.writeUInt32(0x1cb5c415)
        serializer.writeInt32(Int32(this.users.size))
        for (u in this.users) {
            serializer.writeRawBytes(u.toBytes())
        }
        serializer.writeString(this.title)
    }
}

/**
 * messages.addChatUser — 添加群组成员
 */
public class MessagesAddChatUser <: TLObject {
    public var chatId: Int64 = 0
    public var userId: TLObject = InputPeerEmpty()
    public var fwdLimit: Int32 = 100

    public func getConstructorId(): UInt32 { return 0xf24753e3 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.chatId)
        serializer.writeRawBytes(this.userId.toBytes())
        serializer.writeInt32(this.fwdLimit)
    }
}

/**
 * messages.deleteChatUser — 移除群组成员
 */
public class MessagesDeleteChatUser <: TLObject {
    public var chatId: Int64 = 0
    public var userId: TLObject = InputPeerEmpty()

    public func getConstructorId(): UInt32 { return 0xa2185cab }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0)  // flags
        serializer.writeInt64(this.chatId)
        serializer.writeRawBytes(this.userId.toBytes())
    }
}

/**
 * messages.editChatTitle — 修改群组名称
 */
public class MessagesEditChatTitle <: TLObject {
    public var chatId: Int64 = 0
    public var title: String = ""

    public func getConstructorId(): UInt32 { return 0x73783ffd }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.chatId)
        serializer.writeString(this.title)
    }
}

// ==================== Phase C: 频道方法 ====================

/**
 * channels.createChannel — 创建频道
 */
public class ChannelsCreateChannel <: TLObject {
    public var broadcast: Bool = true
    public var megagroup: Bool = false
    public var title: String = ""
    public var about: String = ""

    public func getConstructorId(): UInt32 { return 0x91006571 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.broadcast) { flags = flags | 1 }
        if (this.megagroup) { flags = flags | 2 }
        serializer.writeInt32(flags)
        serializer.writeString(this.title)
        serializer.writeString(this.about)
    }
}

/**
 * channels.editTitle — 编辑频道标题
 */
public class ChannelsEditTitle <: TLObject {
    public var channel: TLObject = InputPeerEmpty()
    public var title: String = ""

    public func getConstructorId(): UInt32 { return 0x566decd0 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.channel.toBytes())
        serializer.writeString(this.title)
    }
}

// ==================== Phase P6-6: 群组头像上传 ====================

/**
 * inputChatUploadedPhoto#bdcdaec0 — 上传新头像
 * flags:#  file:flags.0?InputFile  video:flags.1?InputFile
 * video_start_ts:flags.2?double  video_emoji_markup:flags.3?VideoSize
 * 
 * 简化版：仅传 file（静态头像图片）
 */
public class InputChatUploadedPhoto <: TLObject {
    public var file: TLObject = InputPeerEmpty()  // InputFile from upload

    public func getConstructorId(): UInt32 { return 0xbdcdaec0 }

    public func serialize(serializer: TLSerializer) {
        // flags: bit 0 = has file
        serializer.writeInt32(1)
        serializer.writeRawBytes(this.file.toBytes())
    }
}

/**
 * channels.editPhoto#f12e57c — 修改频道/群组头像
 * channel:InputChannel photo:InputChatPhoto = Updates
 */
public class ChannelsEditPhoto <: TLObject {
    public var channel: TLObject = InputPeerEmpty()
    public var photo: TLObject = InputPeerEmpty()  // InputChatUploadedPhoto

    public func getConstructorId(): UInt32 { return 0xf12e57c }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.channel.toBytes())
        serializer.writeRawBytes(this.photo.toBytes())
    }
}

/**
 * channels.updateUsername — 设置频道用户名
 * Constructor: 0x3514b3de
 * channel:InputChannel username:string = Bool
 */
public class ChannelsUpdateUsername <: TLObject {
    public var channel: TLObject = InputPeerEmpty()
    public var username: String = ""

    public func getConstructorId(): UInt32 { return 0x3514b3de }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.channel.toBytes())
        serializer.writeString(this.username)
    }
}

/**
 * channels.inviteToChannel — 邀请加入频道
 */
public class ChannelsInviteToChannel <: TLObject {
    public var channel: TLObject = InputPeerEmpty()
    public var users: ArrayList<TLObject> = ArrayList<TLObject>()

    public func getConstructorId(): UInt32 { return 0xc9e33d54 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.channel.toBytes())
        serializer.writeUInt32(0x1cb5c415)
        serializer.writeInt32(Int32(this.users.size))
        for (u in this.users) {
            serializer.writeRawBytes(u.toBytes())
        }
    }
}

/**
 * channels.leaveChannel — 退出频道
 */
public class ChannelsLeaveChannel <: TLObject {
    public var channel: TLObject = InputPeerEmpty()

    public func getConstructorId(): UInt32 { return 0xf836aa95 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.channel.toBytes())
    }
}

// ==================== Phase S8: 频道管理增强 ====================

/**
 * channels.deleteChannel — 删除频道/超级群
 * Constructor: 0xc0111fe3
 * channel:InputChannel = Updates
 */
public class ChannelsDeleteChannel <: TLObject {
    public var channel: TLObject = InputPeerEmpty()

    public func getConstructorId(): UInt32 { return 0xc0111fe3 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.channel.toBytes())
    }
}

/**
 * channels.readHistory — 频道已读标记
 */
public class ChannelsReadHistory <: TLObject {
    public var channel: TLObject = InputPeerEmpty()
    public var maxId: Int32 = 0

    public func getConstructorId(): UInt32 { return 0xcc104937 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.channel.toBytes())
        serializer.writeInt32(this.maxId)
    }
}

// ==================== Phase S2: 群组/频道完整信息 ====================

/**
 * channels.getFullChannel — 获取频道/超级群完整信息
 * Constructor: 0x08736a09
 * channel:InputChannel = messages.ChatFull
 */
public class ChannelsGetFullChannel <: TLObject {
    public var channel: TLObject = InputPeerEmpty()  // InputChannel

    public func getConstructorId(): UInt32 { return 0x08736a09 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.channel.toBytes())
    }
}

/**
 * messages.getFullChat — 获取基础群组完整信息
 * Constructor: 0xaeb00b34
 * chat_id:long = messages.ChatFull
 */
public class MessagesGetFullChat <: TLObject {
    public var chatId: Int64 = 0

    public func getConstructorId(): UInt32 { return 0xaeb00b34 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.chatId)
    }
}

// ==================== Phase S6: 编辑群组信息 ====================

/**
 * messages.editChatAbout — 修改群组/频道描述
 * Constructor: 0xdef60797
 * peer:InputPeer about:string = Bool
 */
public class MessagesEditChatAbout <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var about: String = ""

    public func getConstructorId(): UInt32 { return 0xdef60797 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeString(this.about)
    }
}

// ==================== Phase S3: 管理员管理 ====================

/**
 * ChatAdminRights — 管理员权限标志
 * Constructor: 0x5fb224d5
 * 
 * 各 bit 对应的权限：
 * bit 0:  change_info    — 修改群组信息
 * bit 1:  post_messages  — 发送消息（频道）
 * bit 2:  edit_messages   — 编辑消息（频道）
 * bit 3:  delete_messages — 删除消息
 * bit 4:  ban_users      — 封禁用户
 * bit 5:  invite_users   — 邀请用户
 * bit 7:  pin_messages   — 置顶消息
 * bit 9:  add_admins     — 添加管理员
 * bit 10: anonymous      — 匿名发言
 * bit 11: manage_call    — 管理通话
 * bit 12: other          — 其他权限
 * bit 13: manage_topics  — 管理话题
 */
public class ChatAdminRights <: TLObject {
    public var flags: Int32 = 0

    public func getConstructorId(): UInt32 { return 0x5fb224d5 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(this.flags)
    }
}

/**
 * channels.editAdmin — 设置/修改管理员权限
 * Constructor: 0xd33c8902
 * 
 * channel:InputChannel user_id:InputUser admin_rights:ChatAdminRights rank:string
 */
public class ChannelsEditAdmin <: TLObject {
    public var channel: TLObject = InputPeerEmpty()  // InputChannel
    public var userId: TLObject = InputPeerEmpty()    // InputUser
    public var adminRights: ChatAdminRights = ChatAdminRights()
    public var rank: String = ""  // 管理员头衔

    public func getConstructorId(): UInt32 { return 0xd33c8902 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.channel.toBytes())
        serializer.writeRawBytes(this.userId.toBytes())
        serializer.writeRawBytes(this.adminRights.toBytes())
        serializer.writeString(this.rank)
    }
}

// ==================== Phase S4: 封禁管理 ====================

/**
 * ChatBannedRights — 用户被禁止的权限
 * Constructor: 0x9f120418
 * 
 * 设置对应 bit 为 true 表示 **禁止** 该操作
 * bit 0:  view_messages    — 禁止查看消息
 * bit 1:  send_messages    — 禁止发送消息
 * bit 2:  send_media       — 禁止发送媒体
 * bit 3:  send_stickers    — 禁止发送贴纸
 * bit 4:  send_gifs        — 禁止发送 GIF
 * bit 5:  send_games       — 禁止发送游戏
 * bit 6:  send_inline      — 禁止使用内联机器人
 * bit 7:  embed_links      — 禁止嵌入链接
 * bit 8:  send_polls       — 禁止发送投票
 * bit 10: change_info      — 禁止修改群信息
 * bit 15: invite_users     — 禁止邀请用户
 * bit 17: pin_messages     — 禁止置顶消息
 * bit 18: manage_topics    — 禁止管理话题
 * until_date: int (0 = 永久)
 */
public class ChatBannedRights <: TLObject {
    public var flags: Int32 = 0
    public var untilDate: Int32 = 0  // 0 = 永久封禁

    public func getConstructorId(): UInt32 { return 0x9f120418 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(this.flags)
        serializer.writeInt32(this.untilDate)
    }
}

/**
 * channels.editBanned — 封禁/解封成员
 * Constructor: 0x96e6cd81
 * 
 * channel:InputChannel participant:InputPeer banned_rights:ChatBannedRights
 * 
 * 要完全解封：传入 flags=0 的 ChatBannedRights
 * 要踢出群组：设置 view_messages=true (bit 0) 
 */
public class ChannelsEditBanned <: TLObject {
    public var channel: TLObject = InputPeerEmpty()  // InputChannel
    public var participant: TLObject = InputPeerEmpty()  // InputPeer
    public var bannedRights: ChatBannedRights = ChatBannedRights()

    public func getConstructorId(): UInt32 { return 0x96e6cd81 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.channel.toBytes())
        serializer.writeRawBytes(this.participant.toBytes())
        serializer.writeRawBytes(this.bannedRights.toBytes())
    }
}

/**
 * channels.getParticipants — 获取频道成员列表
 */
/**
 * channels.getParticipants — 获取频道成员列表
 * 
 * Phase S7: 支持多种过滤器
 * - 0xde3f3c79 channelParticipantsRecent (无参数)
 * - 0xb4608969 channelParticipantsAdmins (无参数)
 * - 0xb0d1865b channelParticipantsBots (无参数)
 * - 0xa3b54985 channelParticipantsKicked q:string
 * - 0x0702a40e channelParticipantsSearch q:string
 * - 0xbb6ae88d channelParticipantsBanned q:string
 */
public class ChannelsGetParticipants <: TLObject {
    public var channel: TLObject = InputPeerEmpty()
    public var filter: UInt32 = 0xde3f3c79  // channelParticipantsRecent
    public var filterQuery: String = ""  // 用于 search/kicked/banned 过滤器
    public var offset: Int32 = 0
    public var limit: Int32 = 100
    public var hash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x77ced9d0 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.channel.toBytes())
        // filter (boxed)
        serializer.writeUInt32(this.filter)
        // search/kicked/banned 过滤器需要附带 q:string
        if (this.filter == 0x0702a40e || this.filter == 0xa3b54985 || this.filter == 0xbb6ae88d) {
            serializer.writeString(this.filterQuery)
        }
        serializer.writeInt32(this.offset)
        serializer.writeInt32(this.limit)
        serializer.writeInt64(this.hash)
    }
}

// ==================== 用户方法 ====================

public class UsersGetFullUser <: TLObject {
    public var id: TLObject = InputPeerSelf()

    public func getConstructorId(): UInt32 { return 0xb60f5918 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.id.toBytes())
    }
}

public class MessagesReadHistory <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var maxId: Int32 = 0

    public func getConstructorId(): UInt32 { return 0x0e306d3a }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeInt32(this.maxId)
    }
}

// ==================== Phase D: 文件上传/下载方法 ====================

/**
 * upload.saveFilePart — 上传文件块
 */
public class UploadSaveFilePart <: TLObject {
    public var fileId: Int64 = 0
    public var filePart: Int32 = 0
    public var bytes: Array<Byte> = Array<Byte>(0, repeat: 0)

    public func getConstructorId(): UInt32 { return 0xb304a621 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.fileId)
        serializer.writeInt32(this.filePart)
        serializer.writeBytes(this.bytes)
    }
}

/**
 * upload.saveBigFilePart — 上传大文件块
 */
public class UploadSaveBigFilePart <: TLObject {
    public var fileId: Int64 = 0
    public var filePart: Int32 = 0
    public var fileTotalParts: Int32 = 0
    public var bytes: Array<Byte> = Array<Byte>(0, repeat: 0)

    public func getConstructorId(): UInt32 { return 0xde7b673d }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.fileId)
        serializer.writeInt32(this.filePart)
        serializer.writeInt32(this.fileTotalParts)
        serializer.writeBytes(this.bytes)
    }
}

/**
 * upload.getFile — 下载文件
 */
public class UploadGetFile <: TLObject {
    public var precise: Bool = false
    public var cdnSupported: Bool = false
    public var location: TLObject = InputPeerEmpty()  // InputFileLocation
    public var offset: Int64 = 0
    public var limit: Int32 = 524288  // 512KB default

    public func getConstructorId(): UInt32 { return 0xbe5335be }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.precise) { flags = flags | 1 }
        if (this.cdnSupported) { flags = flags | 2 }
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.location.toBytes())
        serializer.writeInt64(this.offset)
        serializer.writeInt32(this.limit)
    }
}

/**
 * inputDocumentFileLocation — 文档文件位置
 */
public class InputDocumentFileLocation <: TLObject {
    public var id: Int64 = 0
    public var accessHash: Int64 = 0
    public var fileReference: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var thumbSize: String = ""

    public func getConstructorId(): UInt32 { return 0xbad07584 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.id)
        serializer.writeInt64(this.accessHash)
        serializer.writeBytes(this.fileReference)
        serializer.writeString(this.thumbSize)
    }
}

/**
 * inputPhotoFileLocation — 图片文件位置
 */
public class InputPhotoFileLocation <: TLObject {
    public var id: Int64 = 0
    public var accessHash: Int64 = 0
    public var fileReference: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var thumbSize: String = ""

    public func getConstructorId(): UInt32 { return 0x40181ffe }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.id)
        serializer.writeInt64(this.accessHash)
        serializer.writeBytes(this.fileReference)
        serializer.writeString(this.thumbSize)
    }
}

/**
 * inputPeerPhotoFileLocation — 用户/群组头像位置
 */
public class InputPeerPhotoFileLocation <: TLObject {
    public var big: Bool = false
    public var peer: TLObject = InputPeerEmpty()
    public var photoId: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x37257e99 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.big) { flags = flags | 1 }
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeInt64(this.photoId)
    }
}

/**
 * messages.sendMedia — 发送媒体消息
 */
public class MessagesSendMedia <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var media: TLObject = InputPeerEmpty()  // InputMedia
    public var message: String = ""
    public var randomId: Int64 = 0
    public var replyToMsgId: Int32 = 0

    public func getConstructorId(): UInt32 { return 0x7852834e }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.replyToMsgId > 0) { flags = flags | 1 }
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        if (this.replyToMsgId > 0) {
            serializer.writeUInt32(0x22c0f6d5)  // inputReplyToMessage
            serializer.writeInt32(0)
            serializer.writeInt32(this.replyToMsgId)
        }
        serializer.writeRawBytes(this.media.toBytes())
        serializer.writeString(this.message)
        serializer.writeInt64(this.randomId)
    }
}

/**
 * inputMediaUploadedPhoto — 上传图片媒体
 */
public class InputMediaUploadedPhoto <: TLObject {
    public var file: TLObject = InputPeerEmpty()  // InputFile

    public func getConstructorId(): UInt32 { return 0x1e287d04 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0)  // flags
        serializer.writeRawBytes(this.file.toBytes())
    }
}

/**
 * inputMediaUploadedDocument — 上传文档媒体
 */
public class InputMediaUploadedDocument <: TLObject {
    public var file: TLObject = InputPeerEmpty()  // InputFile
    public var mimeType: String = "application/octet-stream"
    public var attributes: ArrayList<TLObject> = ArrayList<TLObject>()

    public func getConstructorId(): UInt32 { return 0x5b38c6c1 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0)  // flags
        serializer.writeRawBytes(this.file.toBytes())
        serializer.writeString(this.mimeType)
        // attributes: Vector<DocumentAttribute>
        serializer.writeUInt32(0x1cb5c415)
        serializer.writeInt32(Int32(this.attributes.size))
        for (attr in this.attributes) {
            serializer.writeRawBytes(attr.toBytes())
        }
    }
}

/**
 * inputFile — 已上传文件引用
 */
public class InputFileUploaded <: TLObject {
    public var id: Int64 = 0
    public var parts: Int32 = 0
    public var name: String = ""
    public var md5Checksum: String = ""

    public func getConstructorId(): UInt32 { return 0xf52ff27f }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.id)
        serializer.writeInt32(this.parts)
        serializer.writeString(this.name)
        serializer.writeString(this.md5Checksum)
    }
}

/**
 * inputFileBig — 已上传大文件引用
 */
public class InputFileBig <: TLObject {
    public var id: Int64 = 0
    public var parts: Int32 = 0
    public var name: String = ""

    public func getConstructorId(): UInt32 { return 0xfa4f0bb5 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.id)
        serializer.writeInt32(this.parts)
        serializer.writeString(this.name)
    }
}

/**
 * documentAttributeFilename — 文件名属性
 */
public class DocumentAttributeFilenameTL <: TLObject {
    public var fileName: String = ""

    public func getConstructorId(): UInt32 { return 0x15590068 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.fileName)
    }
}

/**
 * Phase P6-1: documentAttributeVideo — 视频属性
 * Constructor: 0xd38ff1c2
 * flags:# round_message:flags.0?true supports_streaming:flags.1?true
 * nosound:flags.3?true duration:double w:int h:int
 * preload_prefix_size:flags.2?int video_start_ts:flags.4?double
 * 
 * 简化序列化：仅使用 duration/w/h + supports_streaming
 */
public class DocumentAttributeVideo <: TLObject {
    public var roundMessage: Bool = false
    public var supportsStreaming: Bool = true
    public var duration: Float64 = 0.0
    public var w: Int32 = 0
    public var h: Int32 = 0

    public func getConstructorId(): UInt32 { return 0xd38ff1c2 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.roundMessage) { flags = flags | 1 }
        if (this.supportsStreaming) { flags = flags | 2 }
        serializer.writeInt32(flags)
        serializer.writeDouble(this.duration)
        serializer.writeInt32(this.w)
        serializer.writeInt32(this.h)
    }
}

/**
 * documentAttributeAudio — 音频属性
 * Constructor: 0x9852f9c6
 * flags:# voice:flags.10?true duration:int title:flags.0?string
 *   performer:flags.1?string waveform:flags.2?bytes
 */
public class DocumentAttributeAudioTL <: TLObject {
    public var voice: Bool = false
    public var duration: Int32 = 0
    public var title: String = ""
    public var performer: String = ""
    public var waveform: Array<Byte> = Array<Byte>(0, repeat: 0)

    public func getConstructorId(): UInt32 { return 0x9852f9c6 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.voice) { flags = flags | 1024 }
        if (this.title.size > 0) { flags = flags | 1 }
        if (this.performer.size > 0) { flags = flags | 2 }
        if (this.waveform.size > 0) { flags = flags | 4 }
        serializer.writeInt32(flags)
        serializer.writeInt32(this.duration)
        if (this.title.size > 0) { serializer.writeString(this.title) }
        if (this.performer.size > 0) { serializer.writeString(this.performer) }
        if (this.waveform.size > 0) { serializer.writeBytes(this.waveform) }
    }
}

// ==================== Phase A4: 消息高级操作方法 ====================

/**
 * messages.deleteMessages — 删除消息
 * 对应 TelegramHarmony TLMethods.ets: MessagesDeleteMessages
 */
public class MessagesDeleteMessages <: TLObject {
    public var revoke: Bool = true   // true = 双向删除（对方也删除）
    public var idList: ArrayList<Int32> = ArrayList<Int32>()

    public func getConstructorId(): UInt32 { return 0xe58e95d2 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.revoke) { flags = flags | 1 }
        serializer.writeInt32(flags)
        // Vector<int>
        serializer.writeUInt32(0x1cb5c415)  // vector constructor
        serializer.writeInt32(Int32(this.idList.size))
        for (id in this.idList) {
            serializer.writeInt32(id)
        }
    }
}

/**
 * Phase P1-2: inputDialogPeer — 对话 Peer 封装
 * Constructor: 0xfcaafeb7
 * peer:InputPeer
 */
public class InputDialogPeer <: TLObject {
    public var peer: TLObject = InputPeerEmpty()

    public func getConstructorId(): UInt32 { return 0xfcaafeb7 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.peer.toBytes())
    }
}

/**
 * Phase P1-2: messages.toggleDialogPin — 置顶/取消置顶对话
 * Constructor: 0xa731e257
 * flags:# pinned:flags.0?true peer:InputDialogPeer
 */
public class MessagesToggleDialogPin <: TLObject {
    public var pinned: Bool = true
    public var peer: TLObject = InputDialogPeer()

    public func getConstructorId(): UInt32 { return 0xa731e257 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.pinned) { flags = flags | 1 }
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
    }
}

/**
 * Phase P1-1: messages.deleteHistory — 删除对话历史
 * Constructor: 0xb08f922a
 * flags:# just_clear:flags.0?true revoke:flags.1?true peer:InputPeer max_id:int
 * min_date:flags.2?int max_date:flags.3?int
 */
public class MessagesDeleteHistory <: TLObject {
    public var justClear: Bool = false
    public var revoke: Bool = true
    public var peer: TLObject = InputPeerEmpty()
    public var maxId: Int32 = 0
    public var minDate: Int32 = 0
    public var maxDate: Int32 = 0

    public func getConstructorId(): UInt32 { return 0xb08f922a }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.justClear) { flags = flags | 1 }
        if (this.revoke) { flags = flags | 2 }
        if (this.minDate != 0) { flags = flags | 4 }
        if (this.maxDate != 0) { flags = flags | 8 }
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeInt32(this.maxId)
        if (this.minDate != 0) {
            serializer.writeInt32(this.minDate)
        }
        if (this.maxDate != 0) {
            serializer.writeInt32(this.maxDate)
        }
    }
}

/**
 * channels.deleteMessages — 删除频道消息
 */
public class ChannelsDeleteMessages <: TLObject {
    public var channel: TLObject = InputPeerEmpty()
    public var idList: ArrayList<Int32> = ArrayList<Int32>()

    public func getConstructorId(): UInt32 { return 0x84c1fd4e }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.channel.toBytes())
        serializer.writeUInt32(0x1cb5c415)
        serializer.writeInt32(Int32(this.idList.size))
        for (id in this.idList) {
            serializer.writeInt32(id)
        }
    }
}

/**
 * messages.editMessage — 编辑消息
 * 对应 TelegramHarmony TLMethods.ets: MessagesEditMessage
 */
public class MessagesEditMessage <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var id: Int32 = 0
    public var message: String = ""

    public func getConstructorId(): UInt32 { return 0xdfd14005 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.message.size > 0) { flags = flags | (1 << 11) }  // message flag = bit 11
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeInt32(this.id)
        if (this.message.size > 0) {
            serializer.writeString(this.message)
        }
    }
}

/**
 * messages.forwardMessages — 转发消息
 * 对应 TelegramHarmony TLMethods.ets: MessagesForwardMessages
 */
public class MessagesForwardMessages <: TLObject {
    public var fromPeer: TLObject = InputPeerEmpty()
    public var toPeer: TLObject = InputPeerEmpty()
    public var idList: ArrayList<Int32> = ArrayList<Int32>()
    public var randomIds: ArrayList<Int64> = ArrayList<Int64>()

    public func getConstructorId(): UInt32 { return 0xd5039208 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0)  // flags
        serializer.writeRawBytes(this.fromPeer.toBytes())
        // id: Vector<int>
        serializer.writeUInt32(0x1cb5c415)
        serializer.writeInt32(Int32(this.idList.size))
        for (id in this.idList) {
            serializer.writeInt32(id)
        }
        // random_id: Vector<long>
        serializer.writeUInt32(0x1cb5c415)
        serializer.writeInt32(Int32(this.randomIds.size))
        for (rid in this.randomIds) {
            serializer.writeInt64(rid)
        }
        serializer.writeRawBytes(this.toPeer.toBytes())
    }
}

/**
 * messages.search — 搜索消息
 * 对应 TelegramHarmony TLMethods.ets: MessagesSearch
 */
/**
 * Phase S9: messages.search — 搜索消息（支持媒体类型过滤）
 * 
 * 过滤器类型:
 * - 0x57e2f66c inputMessagesFilterEmpty (默认)
 * - 0x9609a51c inputMessagesFilterPhotos
 * - 0x9fc00e65 inputMessagesFilterVideo
 * - 0x9eddf188 inputMessagesFilterDocument
 * - 0x7ef0dd87 inputMessagesFilterUrl
 * - 0x50f5c392 inputMessagesFilterVoice
 * - 0x3751b49e inputMessagesFilterMusic
 */
public class MessagesSearch <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var q: String = ""
    public var filter: TLObject = InputMessagesFilterEmpty()
    public var offsetId: Int32 = 0
    public var offsetDate: Int32 = 0
    public var addOffset: Int32 = 0
    public var limit: Int32 = 20
    public var maxId: Int32 = 0
    public var minId: Int32 = 0
    public var hash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x29ee847a }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0)  // flags (no from_id, saved_peer_id, saved_reaction, top_msg_id)
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeString(this.q)
        serializer.writeRawBytes(this.filter.toBytes())
        serializer.writeInt32(0)  // min_date
        serializer.writeInt32(0)  // max_date
        serializer.writeInt32(this.offsetId)
        serializer.writeInt32(this.addOffset)
        serializer.writeInt32(this.limit)
        serializer.writeInt32(this.maxId)
        serializer.writeInt32(this.minId)
        serializer.writeInt64(this.hash)
    }
}

/**
 * messages.searchGlobal — 全局搜索消息
 * Constructor: 0x4bc6589a
 * flags:# folder_id:flags.0?int q:string filter:MessagesFilter
 * min_date:int max_date:int offset_rate:int offset_peer:InputPeer
 * offset_id:int limit:int
 */
public class MessagesSearchGlobal <: TLObject {
    public var folderId: Int32 = -1  // -1 = don't send folder_id
    public var q: String = ""
    public var filter: TLObject = InputMessagesFilterEmpty()
    public var minDate: Int32 = 0
    public var maxDate: Int32 = 0
    public var offsetRate: Int32 = 0
    public var offsetPeer: TLObject = InputPeerEmpty()
    public var offsetId: Int32 = 0
    public var limit: Int32 = 20

    public func getConstructorId(): UInt32 { return 0x4bc6589a }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.folderId >= 0) { flags = flags | 1 }
        serializer.writeInt32(flags)
        if (this.folderId >= 0) { serializer.writeInt32(this.folderId) }
        serializer.writeString(this.q)
        serializer.writeRawBytes(this.filter.toBytes())
        serializer.writeInt32(this.minDate)
        serializer.writeInt32(this.maxDate)
        serializer.writeInt32(this.offsetRate)
        serializer.writeRawBytes(this.offsetPeer.toBytes())
        serializer.writeInt32(this.offsetId)
        serializer.writeInt32(this.limit)
    }
}

/**
 * messages.sendMessage 增强版 — 支持回复
 * 当 replyToMsgId > 0 时，发送带回复的消息
 */
public class MessagesSendMessageWithReply <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var message: String = ""
    public var randomId: Int64 = 0
    public var replyToMsgId: Int32 = 0

    public func getConstructorId(): UInt32 { return 0x545cd15a }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.replyToMsgId > 0) { flags = flags | 1 }  // reply_to bit 0
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        // reply_to: InputReplyTo (if flag set)
        if (this.replyToMsgId > 0) {
            // inputReplyToMessage#22c0f6d5
            serializer.writeUInt32(0x22c0f6d5)
            serializer.writeInt32(0)  // flags
            serializer.writeInt32(this.replyToMsgId)  // reply_to_msg_id
        }
        serializer.writeString(this.message)
        serializer.writeInt64(this.randomId)
    }
}

// ==================== Phase H6: 消息 Reactions ====================

/**
 * messages.sendReaction — 发送/切换/移除消息反应
 * 
 * TL Schema: messages.sendReaction#d30d78d4
 * flags:# big:flags.1?true add_to_recent:flags.2?true
 * peer:InputPeer msg_id:int reaction:flags.0?Vector<Reaction>
 * 
 * Returns: Updates
 * 
 * 使用方式:
 * - emoji 非空: 发送该 emoji 作为 reaction（flags = 0x05, bit0 = has reaction, bit2 = add_to_recent）
 * - emoji 为空: 移除所有 reaction（flags = 0, 无 reaction 向量）
 */
/**
 * photos.uploadProfilePhoto — 上传用户头像 (Phase L5)
 * 
 * Constructor: 0x0f94e4f1
 * flags.0: file (InputFile) — 上传的文件
 * flags.1: video (InputFile) — 上传的视频头像
 * flags.3: video_start_ts (double) — 视频起始时间
 * flags.4: video_emoji_markup — emoji markup
 */
public class PhotosUploadProfilePhoto <: TLObject {
    public var file: TLObject = InputPeerEmpty()  // InputFile

    public func getConstructorId(): UInt32 { return 0x0f94e4f1 }

    public func serialize(serializer: TLSerializer) {
        let flags: Int32 = 1  // bit 0: has file
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.file.toBytes())
    }
}

/**
 * photos.deletePhotos — 删除用户头像
 * 
 * Constructor: 0x87cf7f2f
 * id: Vector<InputPhoto>
 */
public class PhotosDeletePhotos <: TLObject {
    public var photoIds: ArrayList<Int64> = ArrayList<Int64>()
    public var accessHashes: ArrayList<Int64> = ArrayList<Int64>()
    public var fileReferences: ArrayList<Array<Byte>> = ArrayList<Array<Byte>>()

    public func getConstructorId(): UInt32 { return 0x87cf7f2f }

    public func serialize(serializer: TLSerializer) {
        // Vector header
        serializer.writeUInt32(0x1cb5c415)
        serializer.writeInt32(Int32(this.photoIds.size))
        for (i in 0..this.photoIds.size) {
            // inputPhoto#3bb3b94a id:long access_hash:long file_reference:bytes
            serializer.writeUInt32(0x3bb3b94a)
            serializer.writeInt64(this.photoIds[i])
            serializer.writeInt64(this.accessHashes[i])
            serializer.writeBytes(this.fileReferences[i])
        }
    }
}

public class MessagesSendReaction <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var msgId: Int32 = 0
    public var emoji: String = ""  // 空 = 移除所有反应

    public func getConstructorId(): UInt32 { return 0xd30d78d4 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.emoji.size > 0) {
            flags = flags | 1   // bit 0: has reaction vector
            flags = flags | 4   // bit 2: add_to_recent
        }
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeInt32(this.msgId)
        // reaction: Vector<Reaction> (if flags bit 0)
        if (this.emoji.size > 0) {
            // Vector header
            serializer.writeUInt32(0x1cb5c415)  // vector constructor
            serializer.writeInt32(1)  // count = 1 (single reaction)
            // reactionEmoji#1b2286b8 emoticon:string
            serializer.writeUInt32(0x1b2286b8)
            serializer.writeString(this.emoji)
        }
    }
}

/**
 * account.getAuthorizations — 获取活跃会话列表 (Phase J2)
 * Constructor: 0xe320c158
 */
/**
 * inputMediaPoll — 发送投票 (Phase I4)
 * Constructor: 0x0f94e4f1 (simplified)
 */
public class InputMediaPoll <: TLObject {
    public var question: String = ""
    public var answers: ArrayList<String> = ArrayList<String>()
    public var multipleChoice: Bool = false

    public func getConstructorId(): UInt32 { return 0x0f94e4f1 }

    public func serialize(serializer: TLSerializer) {
        // poll#86e18161
        serializer.writeUInt32(0x86e18161)
        serializer.writeInt64(0)  // poll id (server assigns)
        let flags: Int32 = if (this.multipleChoice) { 4 } else { 0 }
        serializer.writeInt32(flags)
        serializer.writeString(this.question)
        // answers vector
        serializer.writeUInt32(0x1cb5c415)
        serializer.writeInt32(Int32(this.answers.size))
        var optionIdx: Int32 = 0
        for (answer in this.answers) {
            // pollAnswer#ff16e2ca
            serializer.writeUInt32(0xff16e2ca)
            serializer.writeString(answer)
            let idx = optionIdx
            let option = Array<Byte>(1, { _i: Int64 => UInt8(idx) })
            serializer.writeBytes(option)
            optionIdx += 1
        }
    }
}

/**
 * messages.sendVote — 投票 (Phase I4)
 * Constructor: 0x10ea6184
 */
public class MessagesSendVote <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var msgId: Int32 = 0
    public var options: ArrayList<Array<Byte>> = ArrayList<Array<Byte>>()

    public func getConstructorId(): UInt32 { return 0x10ea6184 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeInt32(this.msgId)
        // options vector
        serializer.writeUInt32(0x1cb5c415)
        serializer.writeInt32(Int32(this.options.size))
        for (option in this.options) {
            serializer.writeBytes(option)
        }
    }
}

/**
 * inputMediaContact — 发送联系人卡片 (Phase I5)
 * Constructor: 0xf8ab7dfb
 */
public class InputMediaContact <: TLObject {
    public var phoneNumber: String = ""
    public var firstName: String = ""
    public var lastName: String = ""
    public var vcard: String = ""

    public func getConstructorId(): UInt32 { return 0xf8ab7dfb }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.phoneNumber)
        serializer.writeString(this.firstName)
        serializer.writeString(this.lastName)
        serializer.writeString(this.vcard)
    }
}

/**
 * messages.setTyping — 发送输入状态 (Phase I7)
 * Constructor: 0x58943ee2
 */
public class MessagesSetTyping <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var action: UInt32 = 0x16bf744e  // sendMessageTypingAction

    public func getConstructorId(): UInt32 { return 0x58943ee2 }

    public func serialize(serializer: TLSerializer) {
        let flags: Int32 = 0
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeUInt32(this.action)
    }
}

/**
 * messages.saveDraft — 保存草稿到服务器
 * Constructor: 0x7ac3d325
 * flags:# no_webpage:flags.1?true invert_media:flags.6?true
 * reply_to:flags.4?InputReplyTo peer:InputPeer message:string
 * entities:flags.3?Vector<MessageEntity> media:flags.5?InputMedia effect:flags.7?long
 */
public class MessagesSaveDraft <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var message: String = ""
    public var replyToMsgId: Int32 = 0

    public func getConstructorId(): UInt32 { return 0x7ac3d325 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.replyToMsgId > 0) { flags = flags | (1 << 4) }
        serializer.writeInt32(flags)
        if (this.replyToMsgId > 0) {
            serializer.writeUInt32(0x22c0f6d5) // inputReplyToMessage
            serializer.writeInt32(0) // flags
            serializer.writeInt32(this.replyToMsgId)
        }
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeString(this.message)
    }
}

public class AccountGetAuthorizations <: TLObject {
    public func getConstructorId(): UInt32 { return 0xe320c158 }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * account.resetAuthorization — 终止指定会话 (Phase J2)
 * Constructor: 0xdf77f3bc
 * hash: long — 会话 hash
 */
/**
 * inputGeoPoint — 地理坐标 (Phase I3)
 * Constructor: 0x48222faf
 */
public class InputGeoPoint <: TLObject {
    public var lat: Float64 = 0.0
    public var long: Float64 = 0.0

    public func getConstructorId(): UInt32 { return 0x48222faf }

    public func serialize(serializer: TLSerializer) {
        let flags: Int32 = 0
        serializer.writeInt32(flags)
        serializer.writeDouble(this.lat)
        serializer.writeDouble(this.long)
    }
}

/**
 * inputMediaGeoPoint — 发送地理位置 (Phase I3)
 * Constructor: 0xf9c44144
 */
public class InputMediaGeoPoint <: TLObject {
    public var geoPoint: InputGeoPoint = InputGeoPoint()

    public func getConstructorId(): UInt32 { return 0xf9c44144 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.geoPoint.toBytes())
    }
}

/**
 * inputMediaGeoLive — 发送实时位置 (Phase I3)
 * Constructor: 0x971fa843
 */
public class InputMediaGeoLive <: TLObject {
    public var geoPoint: InputGeoPoint = InputGeoPoint()
    public var period: Int32 = 900  // 持续时间(秒)

    public func getConstructorId(): UInt32 { return 0x971fa843 }

    public func serialize(serializer: TLSerializer) {
        let flags: Int32 = 1  // bit 0: period
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.geoPoint.toBytes())
        serializer.writeInt32(0)  // heading
        serializer.writeInt32(this.period)
        serializer.writeInt32(0)  // proximity_notification_radius
    }
}

public class AccountResetAuthorization <: TLObject {
    public var hash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0xdf77f3bc }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.hash)
    }
}

// ==================== Phase K: 通话信令 (phone.*) ====================

/**
 * phone.requestCall — 发起通话 (Phase K1)
 * Constructor: 0x42ff96ed
 * flags: bit 0 = video
 * user_id: InputUser
 * random_id: int
 * g_a_hash: bytes (DH gA hash)
 * protocol: PhoneCallProtocol
 */
public class PhoneRequestCall <: TLObject {
    public var isVideo: Bool = false
    public var userId: Int64 = 0
    public var userAccessHash: Int64 = 0
    public var randomId: Int32 = 0
    public var gAHash: Array<Byte> = Array<Byte>(0, repeat: 0)
    // Protocol fields
    public var minLayer: Int32 = 65
    public var maxLayer: Int32 = 92
    public var libraryVersions: ArrayList<String> = ArrayList<String>()

    public func getConstructorId(): UInt32 { return 0x42ff96ed }

    public func serialize(serializer: TLSerializer) {
        let flags: Int32 = if (this.isVideo) { 1 } else { 0 }
        serializer.writeInt32(flags)
        // inputUser#f21158c6 user_id:long access_hash:long
        serializer.writeUInt32(0xf21158c6)
        serializer.writeInt64(this.userId)
        serializer.writeInt64(this.userAccessHash)
        serializer.writeInt32(this.randomId)
        serializer.writeBytes(this.gAHash)
        // phoneCallProtocol#fc878fc8
        serializer.writeUInt32(0xfc878fc8)
        let protocolFlags: Int32 = (1 << 0) | (1 << 1)  // udp_p2p + udp_reflector
        serializer.writeInt32(protocolFlags)
        serializer.writeInt32(this.minLayer)
        serializer.writeInt32(this.maxLayer)
        // library_versions vector — must include ALL versions our tgcalls supports
        // so the peer can negotiate the highest common version
        serializer.writeUInt32(0x1cb5c415)
        if (this.libraryVersions.size == 0) {
            PhoneRequestCall.writeDefaultLibraryVersions(serializer)
        } else {
            serializer.writeInt32(Int32(this.libraryVersions.size))
            for (v in this.libraryVersions) {
                serializer.writeString(v)
            }
        }
    }

    /**
     * Write the full set of tgcalls library versions we support.
     * Must match the versions registered in tgcalls_c_api.cpp Meta::RegisterOne.
     * Order: newest first (peer picks the highest common version).
     */
    public static func writeDefaultLibraryVersions(serializer: TLSerializer) {
        let versions = ["13.0.0", "12.0.0", "11.0.0", "10.0.0", "9.0.0", "8.0.0", "7.0.0", "5.0.0", "2.7.7"]
        serializer.writeInt32(Int32(versions.size))
        for (v in versions) {
            serializer.writeString(v)
        }
    }
}

/**
 * phone.acceptCall — 接受来电 (Phase K1)
 * Constructor: 0x3bd2b4a0
 * peer: InputPhoneCall
 * g_b: bytes (DH gB)
 * protocol: PhoneCallProtocol
 */
public class PhoneAcceptCall <: TLObject {
    public var callId: Int64 = 0
    public var callAccessHash: Int64 = 0
    public var gB: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var minLayer: Int32 = 65
    public var maxLayer: Int32 = 92

    public func getConstructorId(): UInt32 { return 0x3bd2b4a0 }

    public func serialize(serializer: TLSerializer) {
        // inputPhoneCall#1e36fded id:long access_hash:long
        serializer.writeUInt32(0x1e36fded)
        serializer.writeInt64(this.callId)
        serializer.writeInt64(this.callAccessHash)
        serializer.writeBytes(this.gB)
        // phoneCallProtocol#fc878fc8
        serializer.writeUInt32(0xfc878fc8)
        let protocolFlags: Int32 = (1 << 0) | (1 << 1)
        serializer.writeInt32(protocolFlags)
        serializer.writeInt32(this.minLayer)
        serializer.writeInt32(this.maxLayer)
        // library_versions — all supported versions
        serializer.writeUInt32(0x1cb5c415)
        PhoneRequestCall.writeDefaultLibraryVersions(serializer)
    }
}

/**
 * phone.confirmCall — 确认通话 (Phase K1)
 * Constructor: 0x2efe1722
 * peer: InputPhoneCall
 * g_a: bytes
 * key_fingerprint: long
 * protocol: PhoneCallProtocol
 */
public class PhoneConfirmCall <: TLObject {
    public var callId: Int64 = 0
    public var callAccessHash: Int64 = 0
    public var gA: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var keyFingerprint: Int64 = 0
    public var minLayer: Int32 = 65
    public var maxLayer: Int32 = 92

    public func getConstructorId(): UInt32 { return 0x2efe1722 }

    public func serialize(serializer: TLSerializer) {
        // inputPhoneCall
        serializer.writeUInt32(0x1e36fded)
        serializer.writeInt64(this.callId)
        serializer.writeInt64(this.callAccessHash)
        serializer.writeBytes(this.gA)
        serializer.writeInt64(this.keyFingerprint)
        // phoneCallProtocol
        serializer.writeUInt32(0xfc878fc8)
        let protocolFlags: Int32 = (1 << 0) | (1 << 1)
        serializer.writeInt32(protocolFlags)
        serializer.writeInt32(this.minLayer)
        serializer.writeInt32(this.maxLayer)
        // library_versions — all supported versions
        serializer.writeUInt32(0x1cb5c415)
        PhoneRequestCall.writeDefaultLibraryVersions(serializer)
    }
}

/**
 * phone.discardCall — 结束/拒绝通话 (Phase K1)
 * Constructor: 0xb2cbc1c0
 * flags: bit 0 = video
 * peer: InputPhoneCall
 * duration: int
 * reason: PhoneCallDiscardReason
 * connection_id: long
 */
public class PhoneDiscardCall <: TLObject {
    public var isVideo: Bool = false
    public var callId: Int64 = 0
    public var callAccessHash: Int64 = 0
    public var duration: Int32 = 0
    public var reason: String = "hangup"  // hangup, busy, disconnect, missed

    public func getConstructorId(): UInt32 { return 0xb2cbc1c0 }

    public func serialize(serializer: TLSerializer) {
        let flags: Int32 = if (this.isVideo) { 1 } else { 0 }
        serializer.writeInt32(flags)
        // inputPhoneCall
        serializer.writeUInt32(0x1e36fded)
        serializer.writeInt64(this.callId)
        serializer.writeInt64(this.callAccessHash)
        serializer.writeInt32(this.duration)
        // PhoneCallDiscardReason
        if (this.reason == "busy") {
            serializer.writeUInt32(0xfaf7e8c9)  // phoneCallDiscardReasonBusy
        } else if (this.reason == "disconnect") {
            serializer.writeUInt32(0xe095c1a0)  // phoneCallDiscardReasonDisconnect
        } else if (this.reason == "missed") {
            serializer.writeUInt32(0x85e42301)  // phoneCallDiscardReasonMissed
        } else {
            serializer.writeUInt32(0x57adc690)  // phoneCallDiscardReasonHangup
        }
        serializer.writeInt64(0)  // connection_id
    }
}

/**
 * phone.receivedCall — 确认收到来电 (Phase K1)
 * Constructor: 0x17d54f61
 * peer: InputPhoneCall
 */
public class PhoneReceivedCall <: TLObject {
    public var callId: Int64 = 0
    public var callAccessHash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x17d54f61 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0x1e36fded)
        serializer.writeInt64(this.callId)
        serializer.writeInt64(this.callAccessHash)
    }
}

/**
 * phone.getCallConfig — 获取通话配置 (Phase K1)
 * Constructor: 0x55451fa9
 */
public class PhoneGetCallConfig <: TLObject {
    public func getConstructorId(): UInt32 { return 0x55451fa9 }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * phone.saveCallDebug — 保存通话调试数据 (Phase K1)
 * Constructor: 0x277add7e
 * peer: InputPhoneCall
 * debug: DataJSON
 */
public class PhoneSaveCallDebug <: TLObject {
    public var callId: Int64 = 0
    public var callAccessHash: Int64 = 0
    public var debugData: String = "{}"

    public func getConstructorId(): UInt32 { return 0x277add7e }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0x1e36fded)
        serializer.writeInt64(this.callId)
        serializer.writeInt64(this.callAccessHash)
        // dataJSON#7d748d04
        serializer.writeUInt32(0x7d748d04)
        serializer.writeString(this.debugData)
    }
}

/**
 * phone.setCallRating — 评价通话质量 (Phase K1)
 * Constructor: 0x59ead627
 * flags: bit 0 = user_initiative
 * peer: InputPhoneCall
 * rating: int (1-5)
 * comment: string
 */
public class PhoneSetCallRating <: TLObject {
    public var userInitiative: Bool = true
    public var callId: Int64 = 0
    public var callAccessHash: Int64 = 0
    public var rating: Int32 = 5
    public var comment: String = ""

    public func getConstructorId(): UInt32 { return 0x59ead627 }

    public func serialize(serializer: TLSerializer) {
        let flags: Int32 = if (this.userInitiative) { 1 } else { 0 }
        serializer.writeInt32(flags)
        serializer.writeUInt32(0x1e36fded)
        serializer.writeInt64(this.callId)
        serializer.writeInt64(this.callAccessHash)
        serializer.writeInt32(this.rating)
        serializer.writeString(this.comment)
    }
}

// ==================== Signaling Data ====================

/**
 * phone.sendSignalingData — 发送通话信令数据 (Phase K5)
 * Constructor: -8744061 (0xFF7A9383)
 * peer: InputPhoneCall
 * data: bytes
 * Returns: Bool
 * 
 * 参考: Telegram-iOS Api39.swift:11152-11162
 * 在通话 active 状态后，用于双向传输 WebRTC ICE/DTLS 信令数据
 */
public class PhoneSendSignalingData <: TLObject {
    public var callId: Int64 = 0
    public var callAccessHash: Int64 = 0
    public var data: Array<Byte> = Array<Byte>(0, repeat: 0)

    public func getConstructorId(): UInt32 { return 0xFF7A9383 }

    public func serialize(serializer: TLSerializer) {
        // inputPhoneCall#1e36fded id:long access_hash:long
        serializer.writeUInt32(0x1e36fded)
        serializer.writeInt64(this.callId)
        serializer.writeInt64(this.callAccessHash)
        // data:bytes
        serializer.writeBytes(this.data)
    }
}

// ==================== Group Call (phone.*) — TelegramEngine.Calls ====================

/**
 * inputGroupCall#d8aa840f id:long access_hash:long = InputGroupCall
 * 用于 phone.getGroupCall, phone.joinGroupCall 等
 */
public class InputGroupCall <: TLObject {
    public var id: Int64 = 0
    public var accessHash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0xd8aa840f }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.id)
        serializer.writeInt64(this.accessHash)
    }
}

/**
 * phone.getGroupCall — 获取群组通话信息
 * Constructor: 0x0418a0c3 (68699611)
 * call: InputGroupCall, limit: int
 */
public class PhoneGetGroupCall <: TLObject {
    public var callId: Int64 = 0
    public var callAccessHash: Int64 = 0
    public var limit: Int32 = 4

    public func getConstructorId(): UInt32 { return 0x0418a0c3 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0xd8aa840f)
        serializer.writeInt64(this.callId)
        serializer.writeInt64(this.callAccessHash)
        serializer.writeInt32(this.limit)
    }
}

/**
 * phone.createGroupCall — 创建群组通话
 * Constructor: 0x48cd2198 (1221445336)
 * flags:# peer:InputPeer random_id:int title:flags.0?string schedule_date:flags.1?int
 */
public class PhoneCreateGroupCall <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var randomId: Int32 = 0
    public var title: String = ""
    public var scheduleDate: Int32 = 0  // 0 = 不预约

    public func getConstructorId(): UInt32 { return 0x48cd2198 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.title.size > 0) { flags = flags | 1 }
        if (this.scheduleDate > 0) { flags = flags | 2 }
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeInt32(this.randomId)
        if (this.title.size > 0) { serializer.writeString(this.title) }
        if (this.scheduleDate > 0) { serializer.writeInt32(this.scheduleDate) }
    }
}

/**
 * phone.getGroupParticipants — 获取群组通话参与者
 * Constructor: 0xc558d8b3 (-984033109)
 * call:InputGroupCall ids:Vector<InputPeer> sources:Vector<int> offset:string limit:int
 */
public class PhoneGetGroupParticipants <: TLObject {
    public var callId: Int64 = 0
    public var callAccessHash: Int64 = 0
    public var offset: String = ""
    public var limit: Int32 = 50

    public func getConstructorId(): UInt32 { return 0xc558d8b3 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0xd8aa840f)
        serializer.writeInt64(this.callId)
        serializer.writeInt64(this.callAccessHash)
        // ids: vector (empty)
        serializer.writeUInt32(0x1cb5c415)
        serializer.writeInt32(0)
        // sources: vector (empty)
        serializer.writeUInt32(0x1cb5c415)
        serializer.writeInt32(0)
        serializer.writeString(this.offset)
        serializer.writeInt32(this.limit)
    }
}

/**
 * phone.leaveGroupCall — 离开群组通话
 * Constructor: 0x500377f9 (1342404601)
 * call:InputGroupCall source:int
 */
public class PhoneLeaveGroupCall <: TLObject {
    public var callId: Int64 = 0
    public var callAccessHash: Int64 = 0
    public var source: Int32 = 0

    public func getConstructorId(): UInt32 { return 0x500377f9 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0xd8aa840f)
        serializer.writeInt64(this.callId)
        serializer.writeInt64(this.callAccessHash)
        serializer.writeInt32(this.source)
    }
}

/**
 * phone.discardGroupCall — 结束群组通话
 * Constructor: 0x7a7b8b75 (2054648117)
 * call:InputGroupCall
 */
public class PhoneDiscardGroupCall <: TLObject {
    public var callId: Int64 = 0
    public var callAccessHash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x7a7b8b75 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0xd8aa840f)
        serializer.writeInt64(this.callId)
        serializer.writeInt64(this.callAccessHash)
    }
}

// ==================== DH Config ====================

/**
 * messages.getDhConfig — 获取 DH 加密配置 (g, p)
 * Constructor: 0x26cf8950
 * version: int
 * random_length: int
 */
public class MessagesGetDhConfig <: TLObject {
    public var version: Int32 = 0
    public var randomLength: Int32 = 256

    public func getConstructorId(): UInt32 { return 0x26cf8950 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(this.version)
        serializer.writeInt32(this.randomLength)
    }
}

// ==================== Phase S1: 邀请链接管理 ====================

/**
 * messages.exportChatInvite — 创建新的邀请链接
 * Constructor: 0xa02ce5d5
 * 
 * flags:# legacy_revoke_permanent:flags.2?true request_needed:flags.3?true
 * peer:InputPeer expire_date:flags.0?int usage_limit:flags.1?int title:flags.4?string
 */
public class MessagesExportChatInvite <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var expireDate: Int32 = 0      // flags.0  Unix timestamp，0 = 不设置
    public var usageLimit: Int32 = 0      // flags.1  使用上限，0 = 无限
    public var legacyRevokePermanent: Bool = false  // flags.2
    public var requestNeeded: Bool = false            // flags.3
    public var title: String = ""                      // flags.4

    public func getConstructorId(): UInt32 { return 0xa02ce5d5 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.expireDate > 0) { flags = flags | 1 }
        if (this.usageLimit > 0) { flags = flags | 2 }
        if (this.legacyRevokePermanent) { flags = flags | 4 }
        if (this.requestNeeded) { flags = flags | 8 }
        if (this.title.size > 0) { flags = flags | 16 }
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        if (this.expireDate > 0) {
            serializer.writeInt32(this.expireDate)
        }
        if (this.usageLimit > 0) {
            serializer.writeInt32(this.usageLimit)
        }
        if (this.title.size > 0) {
            serializer.writeString(this.title)
        }
    }
}

/**
 * messages.getExportedChatInvites — 获取邀请链接列表
 * Constructor: 0xa2b5a3f6
 *
 * flags:# revoked:flags.3?true peer:InputPeer admin_id:InputUser
 * offset_date:flags.2?int offset_link:flags.2?string limit:int
 */
public class MessagesGetExportedChatInvites <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var adminId: TLObject = InputPeerEmpty()  // InputUser (InputPeerSelf works)
    public var revoked: Bool = false   // flags.3  获取已撤销链接
    public var offsetDate: Int32 = 0   // flags.2
    public var offsetLink: String = "" // flags.2
    public var limit: Int32 = 50

    public func getConstructorId(): UInt32 { return 0xa2b5a3f6 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.offsetDate > 0) { flags = flags | 4 }
        if (this.revoked) { flags = flags | 8 }
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeRawBytes(this.adminId.toBytes())
        if (this.offsetDate > 0) {
            serializer.writeInt32(this.offsetDate)
            serializer.writeString(this.offsetLink)
        }
        serializer.writeInt32(this.limit)
    }
}

/**
 * messages.editExportedChatInvite — 编辑或撤销邀请链接
 * Constructor: 0xbdca2f75
 * 
 * flags:# revoked:flags.2?true peer:InputPeer link:string
 * expire_date:flags.0?int usage_limit:flags.1?int 
 * request_needed:flags.3?true title:flags.4?string
 */
public class MessagesEditExportedChatInvite <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var link: String = ""
    public var revoked: Bool = false         // flags.2  撤销链接
    public var expireDate: Int32 = 0         // flags.0
    public var usageLimit: Int32 = 0         // flags.1
    public var requestNeeded: Bool = false   // flags.3
    public var title: String = ""            // flags.4

    public func getConstructorId(): UInt32 { return 0xbdca2f75 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.expireDate > 0) { flags = flags | 1 }
        if (this.usageLimit > 0) { flags = flags | 2 }
        if (this.revoked) { flags = flags | 4 }
        if (this.requestNeeded) { flags = flags | 8 }
        if (this.title.size > 0) { flags = flags | 16 }
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeString(this.link)
        if (this.expireDate > 0) {
            serializer.writeInt32(this.expireDate)
        }
        if (this.usageLimit > 0) {
            serializer.writeInt32(this.usageLimit)
        }
        if (this.title.size > 0) {
            serializer.writeString(this.title)
        }
    }
}

/**
 * messages.deleteExportedChatInvite#d464a42b peer:InputPeer link:string = Bool
 */
public class MessagesDeleteExportedChatInvite <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var link: String = ""

    public func getConstructorId(): UInt32 { return 0xd464a42b }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeString(this.link)
    }
}

/**
 * messages.getChatInviteImporters#df04dd4e flags:# requested:flags.0?true peer:InputPeer link:flags.1?string offset_date:flags.2?int offset_user:InputUser limit:int = messages.ChatInviteImporters
 */
public class MessagesGetChatInviteImporters <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var link: String = ""
    public var requested: Bool = false
    public var offsetDate: Int32 = 0
    public var offsetUser: TLObject = InputPeerEmpty()
    public var limit: Int32 = 50

    public func getConstructorId(): UInt32 { return 0xdf04dd4e }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.requested) { flags = flags | 1 }
        if (this.link.size > 0) { flags = flags | 2 }
        if (this.offsetDate > 0) { flags = flags | 4 }
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        if (this.link.size > 0) {
            serializer.writeString(this.link)
        }
        if (this.offsetDate > 0) {
            serializer.writeInt32(this.offsetDate)
            serializer.writeRawBytes(this.offsetUser.toBytes())
        }
        serializer.writeInt32(this.limit)
    }
}

// ==================== Phase Q10: 消息置顶 ====================

/**
 * messages.updatePinnedMessage — 置顶/取消置顶消息
 * 
 * TL Schema: messages.updatePinnedMessage#d2aaf7ec 
 *   flags:# silent:flags.0?true unpin:flags.1?true pm_oneside:flags.2?true 
 *   peer:InputPeer id:int = Updates;
 * 
 * @param peer 对话的 InputPeer
 * @param id 要置顶的消息 ID
 * @param unpin 是否取消置顶（true = 取消）
 * @param silent 是否静默（不通知群成员）
 */
// ==================== Phase T4.1: Notification Settings ====================

/**
 * account.getNotifySettings#12b3ad31 peer:InputNotifyPeer = PeerNotifySettings
 */
public class AccountGetNotifySettings <: TLObject {
    public var peerType: String = "users"  // "users", "chats", "broadcasts"
    
    public func getConstructorId(): UInt32 { return 0x12b3ad31 }
    
    public func serialize(serializer: TLSerializer) {
        // InputNotifyPeer based on type
        if (this.peerType == "users") {
            serializer.writeUInt32(0x193b4417)  // inputNotifyUsers
        } else if (this.peerType == "chats") {
            serializer.writeUInt32(0x4a95e84e)  // inputNotifyChats
        } else if (this.peerType == "broadcasts") {
            serializer.writeUInt32(0xb1db7c7e)  // inputNotifyBroadcasts
        } else {
            serializer.writeUInt32(0x193b4417)  // default to users
        }
    }
}

/**
 * account.updateNotifySettings#84be5b93 peer:InputNotifyPeer settings:InputPeerNotifySettings = Bool
 */
public class AccountUpdateNotifySettings <: TLObject {
    public var peerType: String = "users"
    public var muteUntil: Int32 = 0       // 0 = unmute, 2147483647 = mute forever
    public var showPreviews: Bool = true
    public var silent: Bool = false
    
    public func getConstructorId(): UInt32 { return 0x84be5b93 }
    
    public func serialize(serializer: TLSerializer) {
        // InputNotifyPeer
        if (this.peerType == "users") {
            serializer.writeUInt32(0x193b4417)
        } else if (this.peerType == "chats") {
            serializer.writeUInt32(0x4a95e84e)
        } else if (this.peerType == "broadcasts") {
            serializer.writeUInt32(0xb1db7c7e)
        } else {
            serializer.writeUInt32(0x193b4417)
        }
        // InputPeerNotifySettings#cacb6ae2 flags:# show_previews:flags.0?Bool mute_until:flags.2?int ...
        var flags: Int32 = 0
        flags = flags | 1   // bit 0: show_previews present
        flags = flags | 4   // bit 2: mute_until present
        flags = flags | 8   // bit 3: silent present
        serializer.writeUInt32(0xcacb6ae2)
        serializer.writeInt32(flags)
        // show_previews (boolTrue / boolFalse)
        if (this.showPreviews) {
            serializer.writeUInt32(0x997275b5)  // boolTrue
        } else {
            serializer.writeUInt32(0xbc799737)  // boolFalse
        }
        // mute_until
        serializer.writeInt32(this.muteUntil)
        // silent (boolTrue / boolFalse)  
        if (this.silent) {
            serializer.writeUInt32(0x997275b5)
        } else {
            serializer.writeUInt32(0xbc799737)
        }
    }
}

/**
 * Phase P1-3: account.updateNotifySettings — 单个对话的静音设置
 * 使用 inputNotifyPeer#b8bc5b0c(peer:InputPeer) 代替全局分类
 */
public class AccountUpdatePeerNotifySettings <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var muteUntil: Int32 = 0
    public var showPreviews: Bool = true
    public var silent: Bool = false

    public func getConstructorId(): UInt32 { return 0x84be5b93 }

    public func serialize(serializer: TLSerializer) {
        // inputNotifyPeer#b8bc5b0c peer:InputPeer
        serializer.writeUInt32(0xb8bc5b0c)
        serializer.writeRawBytes(this.peer.toBytes())
        // InputPeerNotifySettings#cacb6ae2
        var flags: Int32 = 0
        flags = flags | 1   // bit 0: show_previews present
        flags = flags | 4   // bit 2: mute_until present
        flags = flags | 8   // bit 3: silent present
        serializer.writeUInt32(0xcacb6ae2)
        serializer.writeInt32(flags)
        if (this.showPreviews) {
            serializer.writeUInt32(0x997275b5)  // boolTrue
        } else {
            serializer.writeUInt32(0xbc799737)  // boolFalse
        }
        serializer.writeInt32(this.muteUntil)
        if (this.silent) {
            serializer.writeUInt32(0x997275b5)
        } else {
            serializer.writeUInt32(0xbc799737)
        }
    }
}

/**
 * Phase P3-1: account.updateProfile — 更新用户资料（姓名/bio）
 * Constructor: 0x78515775
 * flags:# first_name:flags.0?string last_name:flags.1?string about:flags.2?string
 */
public class AccountUpdateProfile <: TLObject {
    public var firstName: ?String = None
    public var lastName: ?String = None
    public var about: ?String = None

    public func getConstructorId(): UInt32 { return 0x78515775 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        match (this.firstName) {
            case Some(_) => flags = flags | 1
            case None => ()
        }
        match (this.lastName) {
            case Some(_) => flags = flags | 2
            case None => ()
        }
        match (this.about) {
            case Some(_) => flags = flags | 4
            case None => ()
        }
        serializer.writeInt32(flags)
        match (this.firstName) {
            case Some(v) => serializer.writeString(v)
            case None => ()
        }
        match (this.lastName) {
            case Some(v) => serializer.writeString(v)
            case None => ()
        }
        match (this.about) {
            case Some(v) => serializer.writeString(v)
            case None => ()
        }
    }
}

// ==================== Phase T4.2: Privacy Settings ====================

/**
 * account.getPrivacy#dadbc950 key:InputPrivacyKey = account.PrivacyRules
 * 
 * InputPrivacyKey constructors:
 *   inputPrivacyKeyStatusTimestamp#4f96cb18
 *   inputPrivacyKeyChatInvite#bdfb0426
 *   inputPrivacyKeyPhoneCall#fabadc5f
 *   inputPrivacyKeyPhoneP2P#db9e70d2
 *   inputPrivacyKeyForwards#a4dd4c08
 *   inputPrivacyKeyProfilePhoto#5719bacc
 *   inputPrivacyKeyPhoneNumber#0352dafa
 *   inputPrivacyKeyAddedByPhone#d1219bdd
 *   inputPrivacyKeyVoiceMessages#aee69d68
 *   inputPrivacyKeyAbout#3823cc40
 */
public class AccountGetPrivacy <: TLObject {
    public var keyConstructor: UInt32 = 0x4f96cb18  // default: statusTimestamp
    
    public func getConstructorId(): UInt32 { return 0xdadbc950 }
    
    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(this.keyConstructor)
    }
}

/**
 * account.setPrivacy#c9f81ce8 key:InputPrivacyKey rules:Vector<InputPrivacyRule> = account.PrivacyRules
 * 
 * InputPrivacyRule constructors:
 *   inputPrivacyValueAllowAll#184b35ce
 *   inputPrivacyValueAllowContacts#0d09e07b
 *   inputPrivacyValueDisallowAll#d66b66c9
 */
public class AccountSetPrivacy <: TLObject {
    public var keyConstructor: UInt32 = 0x4f96cb18
    public var ruleConstructor: UInt32 = 0x184b35ce  // default: allowAll
    
    public func getConstructorId(): UInt32 { return 0xc9f81ce8 }
    
    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(this.keyConstructor)
        // Vector of rules (single rule)
        serializer.writeUInt32(0x1cb5c415)  // vector constructor
        serializer.writeInt32(1)  // count = 1
        serializer.writeUInt32(this.ruleConstructor)
    }
}

/**
 * contacts.getBlocked#9a868f80 flags:# my_stories_from:flags.0?true offset:int limit:int = contacts.Blocked
 */
public class ContactsGetBlocked <: TLObject {
    public var offset: Int32 = 0
    public var limit: Int32 = 100
    
    public func getConstructorId(): UInt32 { return 0x9a868f80 }
    
    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0)  // flags
        serializer.writeInt32(this.offset)
        serializer.writeInt32(this.limit)
    }
}

// ==================== Phase T4.8: Language Settings ====================

/**
 * langpack.getLanguages#42c6978f lang_code:string = Vector<LangPackLanguage>
 */
public class LangpackGetLanguages <: TLObject {
    public var langCode: String = ""
    
    public func getConstructorId(): UInt32 { return 0x42c6978f }
    
    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.langCode)
    }
}

/**
 * langpack.getStrings#efea3803 lang_pack:string lang_code:string keys:Vector<string> = Vector<LangPackString>
 */
public class LangpackGetStrings <: TLObject {
    public var langPack: String = "android"
    public var langCode: String = "en"
    public var keys: ArrayList<String> = ArrayList<String>()

    public func getConstructorId(): UInt32 { return 0xefea3803 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.langPack)
        serializer.writeString(this.langCode)
        // Vector<string>
        serializer.writeUInt32(0x1cb5c415)
        serializer.writeInt32(Int32(this.keys.size))
        for (k in this.keys) {
            serializer.writeString(k)
        }
    }
}

public class MessagesUpdatePinnedMessage <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var id: Int32 = 0
    public var unpin: Bool = false
    public var silent: Bool = true  // 默认静默

    public func getConstructorId(): UInt32 { return 0xd2aaf7ec }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.silent) { flags = flags | 1 }   // bit 0: silent
        if (this.unpin) { flags = flags | 2 }     // bit 1: unpin
        serializer.writeInt32(flags)
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeInt32(this.id)
    }
}

// ==================== Phase P3-2: Username Management ====================

/**
 * account.checkUsername#2714d86c username:string = Bool
 * 检查用户名是否可用
 */
public class AccountCheckUsername <: TLObject {
    public var username: String = ""

    public func getConstructorId(): UInt32 { return 0x2714d86c }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.username)
    }
}

/**
 * account.updateUsername#3e0bdd7c username:string = User
 * 更新当前用户的用户名
 */
public class AccountUpdateUsername <: TLObject {
    public var username: String = ""

    public func getConstructorId(): UInt32 { return 0x3e0bdd7c }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.username)
    }
}

// ==================== Phase P4-1: 2FA Auth ====================

/**
 * account.getPassword#548a30f5 = account.Password
 * 获取当前账号的 2FA 密码参数 (SRP)
 */
public class AccountGetPassword <: TLObject {
    public func getConstructorId(): UInt32 { return 0x548a30f5 }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * inputCheckPasswordSRP#d27ff082 srp_id:long A:bytes M1:bytes = InputCheckPasswordSRP
 */
public class InputCheckPasswordSRP <: TLObject {
    public var srpId: Int64 = 0
    public var srpA: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var srpM1: Array<Byte> = Array<Byte>(0, repeat: 0)

    public func getConstructorId(): UInt32 { return 0xd27ff082 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.srpId)
        serializer.writeBytes(this.srpA)
        serializer.writeBytes(this.srpM1)
    }
}

/**
 * auth.checkPassword#d18b4d16 password:InputCheckPasswordSRP = auth.Authorization
 * 使用 SRP 密码验证完成 2FA 登录
 */
public class AuthCheckPassword <: TLObject {
    public var password: InputCheckPasswordSRP = InputCheckPasswordSRP()

    public func getConstructorId(): UInt32 { return 0xd18b4d16 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(this.password.getConstructorId())
        this.password.serialize(serializer)
    }
}

/**
 * auth.requestPasswordRecovery#d897bc66 = auth.PasswordRecovery
 * Request recovery code for 2FA (only if recovery email configured)
 */
public class AuthRequestPasswordRecovery <: TLObject {
    public func getConstructorId(): UInt32 { return 0xd897bc66 }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * auth.recoverPassword#37096c70 flags:# code:string new_settings:flags.0?account.PasswordInputSettings = auth.Authorization
 * Reset 2FA using recovery code from email
 */
public class AuthRecoverPassword <: TLObject {
    public var code: String = ""

    public func getConstructorId(): UInt32 { return 0x37096c70 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0)  // flags: no new_settings
        serializer.writeString(this.code)
    }
}

/**
 * account.deleteAccount#a2c0cf74 flags:# reason:string password:flags.0?InputCheckPasswordSRP = Bool
 * Delete account. Omit password for 2FA accounts to trigger 7-day delayed deletion.
 */
public class AccountDeleteAccount <: TLObject {
    public var reason: String = ""
    public var hasPassword: Bool = false
    public var password: InputCheckPasswordSRP = InputCheckPasswordSRP()

    public func getConstructorId(): UInt32 { return 0xa2c0cf74 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.hasPassword) { flags = flags | 1 }
        serializer.writeInt32(flags)
        serializer.writeString(this.reason)
        if (this.hasPassword) {
            serializer.writeUInt32(this.password.getConstructorId())
            this.password.serialize(serializer)
        }
    }
}

// ==================== Phase P4-6: 2FA Password Settings ====================

/**
 * account.updatePasswordSettings#a59b102f 
 * password:InputCheckPasswordSRP new_settings:account.PasswordInputSettings = Bool
 * 
 * account.passwordInputSettings#c23727c9
 *   flags:# new_algo:flags.0?PasswordKdfAlgo new_password_hash:flags.0?bytes 
 *   hint:flags.0?string email:flags.1?string
 */
public class AccountUpdatePasswordSettings <: TLObject {
    // Current password proof (empty if no password set)
    public var hasCurrentPassword: Bool = false
    public var currentPasswordSRP: InputCheckPasswordSRP = InputCheckPasswordSRP()

    // New settings
    public var setNewPassword: Bool = false   // flags.0: set new password
    public var algoSalt1: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var algoSalt2: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var algoG: Int32 = 0
    public var algoP: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var newPasswordHash: Array<Byte> = Array<Byte>(0, repeat: 0)  // v = g^x mod p
    public var hint: String = ""
    public var setEmail: Bool = false          // flags.1: set email
    public var email: String = ""

    public func getConstructorId(): UInt32 { return 0xa59b102f }

    public func serialize(serializer: TLSerializer) {
        // password: InputCheckPasswordSRP (boxed)
        if (this.hasCurrentPassword) {
            serializer.writeUInt32(this.currentPasswordSRP.getConstructorId())
            this.currentPasswordSRP.serialize(serializer)
        } else {
            // inputCheckPasswordEmpty#d27ff082 — actually this is SRP, the empty one is different
            // inputCheckPasswordEmpty = no constructor fields, just send constructorId
            serializer.writeUInt32(0xd27ff082)
            // For empty: we reuse InputCheckPasswordSRP with zeros
            serializer.writeInt64(0)          // srp_id
            serializer.writeBytes(Array<Byte>(0, repeat: 0))  // A
            serializer.writeBytes(Array<Byte>(0, repeat: 0))  // M1
        }

        // new_settings: account.passwordInputSettings#c23727c9
        serializer.writeUInt32(0xc23727c9)
        var flags: Int32 = 0
        if (this.setNewPassword) { flags = flags | 1 }
        if (this.setEmail) { flags = flags | 2 }
        serializer.writeInt32(flags)

        if (this.setNewPassword) {
            // new_algo: passwordKdfAlgoSHA256SHA256PBKDF2HMACSHA512iter100000SHA256ModPow
            // Constructor: 0x3a912d4a
            serializer.writeUInt32(0x3a912d4a)
            serializer.writeBytes(this.algoSalt1)
            serializer.writeBytes(this.algoSalt2)
            serializer.writeInt32(this.algoG)
            serializer.writeBytes(this.algoP)

            // new_password_hash: bytes (the verifier v, or empty to disable)
            serializer.writeBytes(this.newPasswordHash)

            // hint: string
            serializer.writeString(this.hint)
        }

        if (this.setEmail) {
            serializer.writeString(this.email)
        }
    }
}

/**
 * account.resetPassword#9308ce1b = account.ResetPasswordResult
 * Initiate 2FA password reset (logged-in user). Returns Ok / RequestedWait(until_date) / FailedWait(retry_date)
 */
public class AccountResetPassword <: TLObject {
    public func getConstructorId(): UInt32 { return 0x9308ce1b }
    public func serialize(serializer: TLSerializer) {}
}

// ==================== Settings: account.getAccountTTL / setAccountTTL ====================

/**
 * account.daysTTL#b8d0afdf days:int = account.AccountDaysTTL
 * 账号自毁天数（0=禁用）
 */
public class AccountDaysTTL <: TLObject {
    public var days: Int32 = 0

    public func getConstructorId(): UInt32 { return 0xb8d0afdf }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(this.days)
    }
}

/**
 * account.getAccountTTL#8fc711d = account.AccountDaysTTL
 * 获取账号自毁天数
 */
public class AccountGetAccountTTL <: TLObject {
    public func getConstructorId(): UInt32 { return 0x8fc711d }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * account.setAccountTTL#2442485e ttl:AccountDaysTTL = Bool
 * 设置账号自毁天数（不活跃后自动删除账号）
 */
public class AccountSetAccountTTL <: TLObject {
    public var days: Int32 = 0

    public func getConstructorId(): UInt32 { return 0x2442485e }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0xb8d0afdf)  // account.daysTTL
        serializer.writeInt32(this.days)
    }
}

// ==================== Phase P4-2: Block/Unblock ====================

/**
 * contacts.block#2e2e8734 flags:# my_stories_from:flags.0?true id:InputPeer = Bool
 */
public class ContactsBlock <: TLObject {
    public var id: TLObject = InputPeerEmpty()

    public func getConstructorId(): UInt32 { return 0x2e2e8734 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0)  // flags = 0 (main blocklist)
        serializer.writeRawBytes(this.id.toBytes())
    }
}

/**
 * contacts.unblock#b550d328 flags:# my_stories_from:flags.0?true id:InputPeer = Bool
 */
public class ContactsUnblock <: TLObject {
    public var id: TLObject = InputPeerEmpty()

    public func getConstructorId(): UInt32 { return 0xb550d328 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0)  // flags = 0
        serializer.writeRawBytes(this.id.toBytes())
    }
}

/**
 * contacts.resetSaved#879537f1 = Bool
 */
public class ContactsResetSaved <: TLObject {
    public func getConstructorId(): UInt32 { return 0x879537f1 }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * contacts.getLocated#d348bc44 flags:# background:flags.1?true geo_point:InputGeoPoint self_expires:flags.0?int = Updates
 */
public class ContactsGetLocated <: TLObject {
    public var geoPoint: InputGeoPoint = InputGeoPoint()

    public func getConstructorId(): UInt32 { return 0xd348bc44 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(0)  // flags = 0 (no optional fields)
        serializer.writeRawBytes(this.geoPoint.toBytes())
    }
}

// ==================== Folders: Archive (folder_id 0=main, 1=archive) ====================

/**
 * inputFolderPeer#fbd2c296 peer:InputPeer folder_id:int = InputFolderPeer
 * 用于 folders.editPeerFolders 将对话移入/移出归档
 */
public class InputFolderPeer <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var folderId: Int32 = 0

    public func getConstructorId(): UInt32 { return 0xfbd2c296 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0xfbd2c296)
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeInt32(this.folderId)
    }
}

/**
 * folders.editPeerFolders#6847d0ab folder_peers:Vector<InputFolderPeer> = Updates
 * 将对话移入指定文件夹（0=主列表，1=归档）
 */
public class FoldersEditPeerFolders <: TLObject {
    public var folderPeers: ArrayList<InputFolderPeer> = ArrayList<InputFolderPeer>()

    public func getConstructorId(): UInt32 { return 0x6847d0ab }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0x6847d0ab)
        serializer.writeInt32(Int32(this.folderPeers.size))
        for (fp in this.folderPeers) {
            serializer.writeRawBytes(fp.toBytes())
        }
    }
}

// ==================== Phase P6-10: Change Phone Number ====================

/**
 * account.sendChangePhoneCode#82574ae5 phone_number:string settings:CodeSettings = auth.SentCode
 */
public class AccountSendChangePhoneCode <: TLObject {
    public var phoneNumber: String = ""

    public func getConstructorId(): UInt32 { return 0x82574ae5 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.phoneNumber)
        // CodeSettings#ad253d78 flags:#
        serializer.writeUInt32(0xad253d78)
        serializer.writeInt32(0)  // flags = 0 (default settings)
    }
}

/**
 * account.changePhone#70c32edb phone_number:string phone_code_hash:string phone_code:string = User
 */
public class AccountChangePhone <: TLObject {
    public var phoneNumber: String = ""
    public var phoneCodeHash: String = ""
    public var phoneCode: String = ""

    public func getConstructorId(): UInt32 { return 0x70c32edb }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.phoneNumber)
        serializer.writeString(this.phoneCodeHash)
        serializer.writeString(this.phoneCode)
    }
}

// ==================== Telegram Passport (SecureId) ====================

/**
 * account.getAuthorizationForm#a929597a bot_id:long scope:string public_key:string = account.AuthorizationForm
 */
public class AccountGetAuthorizationForm <: TLObject {
    public var botId: Int64 = 0
    public var scope: String = ""
    public var publicKey: String = ""

    public func getConstructorId(): UInt32 { return 0xa929597a }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.botId)
        serializer.writeString(this.scope)
        serializer.writeString(this.publicKey)
    }
}

/**
 * account.acceptAuthorization#f3ed4c73 bot_id:long scope:string public_key:string value_hashes:Vector<SecureValueHash> credentials:SecureCredentialsEncrypted = Bool
 */
public class AccountAcceptAuthorization <: TLObject {
    public var botId: Int64 = 0
    public var scope: String = ""
    public var publicKey: String = ""
    public var valueHashesBytes: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var credentialsBytes: Array<Byte> = Array<Byte>(0, repeat: 0)

    public func getConstructorId(): UInt32 { return 0xf3ed4c73 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.botId)
        serializer.writeString(this.scope)
        serializer.writeString(this.publicKey)
        serializer.writeRawBytes(this.valueHashesBytes)
        serializer.writeRawBytes(this.credentialsBytes)
    }
}

/**
 * SecureValueType constructors for Passport
 */
public class SecureValueTypePassport <: TLObject {
    public func getConstructorId(): UInt32 { return 0x3dac6a00 }
    public func serialize(serializer: TLSerializer) {}
}

public class SecureValueTypeDriverLicense <: TLObject {
    public func getConstructorId(): UInt32 { return 0x06e42544 }
    public func serialize(serializer: TLSerializer) {}
}

public class SecureValueTypeIdentityCard <: TLObject {
    public func getConstructorId(): UInt32 { return 0xa0d0744b }
    public func serialize(serializer: TLSerializer) {}
}

public class SecureValueTypePersonalDetails <: TLObject {
    public func getConstructorId(): UInt32 { return 0x9d2a81e3 }
    public func serialize(serializer: TLSerializer) {}
}

public class SecureValueTypeAddress <: TLObject {
    public func getConstructorId(): UInt32 { return 0xcbe31e26 }
    public func serialize(serializer: TLSerializer) {}
}

public class SecureValueTypePhone <: TLObject {
    public func getConstructorId(): UInt32 { return 0xb320aadb }
    public func serialize(serializer: TLSerializer) {}
}

public class SecureValueTypeEmail <: TLObject {
    public func getConstructorId(): UInt32 { return 0x8e3ca7ee }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * account.getSecureValue#73665bc2 types:Vector<SecureValueType> = Vector<SecureValue>
 */
public class AccountGetSecureValue <: TLObject {
    public var typeObjects: ArrayList<TLObject> = ArrayList<TLObject>()

    public func getConstructorId(): UInt32 { return 0x73665bc2 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(TLConstructors.VECTOR)
        serializer.writeInt32(Int32(this.typeObjects.size))
        for (t in this.typeObjects) {
            serializer.writeUInt32(t.getConstructorId())
            t.serialize(serializer)
        }
    }
}

/**
 * account.saveSecureValue#899fe31d value:InputSecureValue secure_secret_id:long = SecureValue
 */
public class AccountSaveSecureValue <: TLObject {
    public var valueBytes: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var secureSecretId: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x899fe31d }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.valueBytes)
        serializer.writeInt64(this.secureSecretId)
    }
}

/**
 * account.deleteSecureValue#b880bc4b types:Vector<SecureValueType> = Bool
 */
public class AccountDeleteSecureValue <: TLObject {
    public var typeObjects: ArrayList<TLObject> = ArrayList<TLObject>()

    public func getConstructorId(): UInt32 { return 0xb880bc4b }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(TLConstructors.VECTOR)
        serializer.writeInt32(Int32(this.typeObjects.size))
        for (t in this.typeObjects) {
            serializer.writeUInt32(t.getConstructorId())
            t.serialize(serializer)
        }
    }
}

/**
 * account.sendVerifyPhoneCode#a5a356f9 phone_number:string settings:CodeSettings = auth.SentCode
 */
public class AccountSendVerifyPhoneCode <: TLObject {
    public var phoneNumber: String = ""

    public func getConstructorId(): UInt32 { return 0xa5a356f9 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.phoneNumber)
        serializer.writeUInt32(0xad253d78)
        serializer.writeInt32(0)
    }
}

/**
 * account.verifyPhone#4dd3a7f6 phone_number:string phone_code_hash:string phone_code:string = Bool
 */
public class AccountVerifyPhone <: TLObject {
    public var phoneNumber: String = ""
    public var phoneCodeHash: String = ""
    public var phoneCode: String = ""

    public func getConstructorId(): UInt32 { return 0x4dd3a7f6 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeString(this.phoneNumber)
        serializer.writeString(this.phoneCodeHash)
        serializer.writeString(this.phoneCode)
    }
}

/**
 * account.sendVerifyEmailCode#98e037bb purpose:EmailVerifyPurpose email:string = account.SentEmailCode
 * emailVerifyPurposePassport#ec22f596 = EmailVerifyPurpose
 */
public class AccountSendVerifyEmailCode <: TLObject {
    public var email: String = ""

    public func getConstructorId(): UInt32 { return 0x98e037bb }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0xec22f596)
        serializer.writeString(this.email)
    }
}

/**
 * account.verifyEmail#32da4cf purpose:EmailVerifyPurpose verification:EmailVerification = account.EmailVerified
 * emailVerificationCode#922e55a4 code:string = EmailVerification
 */
public class AccountVerifyEmail <: TLObject {
    public var code: String = ""

    public func getConstructorId(): UInt32 { return 0x32da4cf }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0xec22f596)
        serializer.writeUInt32(0x922e55a4)
        serializer.writeString(this.code)
    }
}

// ==================== TelegramEngine.AccountData: registerDevice / unregisterDevice ====================

/**
 * account.registerDevice#ec86017a flags:# no_muted:flags.0?true token_type:int token:string app_sandbox:Bool secret:bytes other_uids:Vector<long> = Bool
 */
public class AccountRegisterDevice <: TLObject {
    public var tokenType: Int32 = 1
    public var token: String = ""
    public var appSandbox: Bool = false
    public var secret: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var otherUids: ArrayList<Int64> = ArrayList<Int64>()
    public var noMuted: Bool = false

    public func getConstructorId(): UInt32 { return 0xec86017a }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.noMuted) { flags = flags | 1 }
        serializer.writeInt32(flags)
        serializer.writeInt32(this.tokenType)
        serializer.writeString(this.token)
        serializer.writeBool(this.appSandbox)
        serializer.writeBytes(this.secret)
        serializer.writeInt32(Int32(this.otherUids.size))
        for (uid in this.otherUids) {
            serializer.writeInt64(uid)
        }
    }
}

/**
 * account.unregisterDevice#6a0d3206 token_type:int token:string other_uids:Vector<long> = Bool
 */
public class AccountUnregisterDevice <: TLObject {
    public var tokenType: Int32 = 1
    public var token: String = ""
    public var otherUids: ArrayList<Int64> = ArrayList<Int64>()

    public func getConstructorId(): UInt32 { return 0x6a0d3206 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(this.tokenType)
        serializer.writeString(this.token)
        serializer.writeInt32(Int32(this.otherUids.size))
        for (uid in this.otherUids) {
            serializer.writeInt64(uid)
        }
    }
}

// ==================== help.TermsOfService ====================

/**
 * help.getTermsOfServiceUpdate#2ca51fd1 = help.TermsOfServiceUpdate
 */
public class HelpGetTermsOfServiceUpdate <: TLObject {
    public func getConstructorId(): UInt32 { return 0x2ca51fd1 }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * help.acceptTermsOfService#ee72f79a id:DataJSON = Bool
 * DataJSON#7d748d04 data:string = DataJSON
 */
public class HelpAcceptTermsOfService <: TLObject {
    public var termsId: String = ""

    public func getConstructorId(): UInt32 { return 0xee72f79a }

    public func serialize(serializer: TLSerializer) {
        serializer.writeUInt32(0x7d748d04)
        serializer.writeString(this.termsId)
    }
}

/**
 * help.getPromoData#c0977421 = help.PromoData
 * 获取服务器建议列表（pending_suggestions, dismissed_suggestions）
 */
public class HelpGetPromoData <: TLObject {
    public func getConstructorId(): UInt32 { return 0xc0977421 }
    public func serialize(serializer: TLSerializer) {}
}

/**
 * help.dismissSuggestion#f50dbaa1 peer:InputPeer suggestion:string = Bool
 * 全局建议使用 InputPeerEmpty
 */
public class HelpDismissSuggestion <: TLObject {
    public var peer: TLObject = InputPeerEmpty()
    public var suggestion: String = ""

    public func getConstructorId(): UInt32 { return 0xf50dbaa1 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.peer.toBytes())
        serializer.writeString(this.suggestion)
    }
}

// ==================== SyncCore: messages.getPinnedDialogs / messages.getSavedGifs ====================

/**
 * messages.getPinnedDialogs#d6b94df2 folder_id:int = messages.PeerDialogs
 * 获取置顶对话列表，用于同步置顶状态
 */
public class MessagesGetPinnedDialogs <: TLObject {
    public var folderId: Int32 = 0

    public func getConstructorId(): UInt32 { return 0xd6b94df2 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt32(this.folderId)
    }
}

/**
 * messages.getSavedGifs#5cf09635 hash:long = messages.SavedGifs
 * 获取已保存的 GIF 列表，用于同步收藏 GIF
 */
public class MessagesGetSavedGifs <: TLObject {
    public var hash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0x5cf09635 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.hash)
    }
}

// ==================== Notification Sound Selection (account.getSavedRingtones / saveRingtone / uploadRingtone) ====================

/**
 * inputDocument#1abfb575 id:long access_hash:long file_reference:bytes = InputDocument
 */
public class InputDocument <: TLObject {
    public var id: Int64 = 0
    public var accessHash: Int64 = 0
    public var fileReference: Array<Byte> = Array<Byte>(0, repeat: 0)

    public func getConstructorId(): UInt32 { return 0x1abfb575 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.id)
        serializer.writeInt64(this.accessHash)
        serializer.writeBytes(this.fileReference)
    }
}

/**
 * account.getSavedRingtones#e1902288 hash:long = account.SavedRingtones
 */
public class AccountGetSavedRingtones <: TLObject {
    public var hash: Int64 = 0

    public func getConstructorId(): UInt32 { return 0xe1902288 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeInt64(this.hash)
    }
}

/**
 * account.saveRingtone#3dea5b03 id:InputDocument unsave:Bool = account.SavedRingtone
 */
public class AccountSaveRingtone <: TLObject {
    public var id: TLObject = InputPeerEmpty()  // InputDocument
    public var unsave: Bool = false

    public func getConstructorId(): UInt32 { return 0x3dea5b03 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.id.toBytes())
        serializer.writeBool(this.unsave)
    }
}

/**
 * account.uploadRingtone#831a83a2 file:InputFile file_name:string mime_type:string = Document
 */
public class AccountUploadRingtone <: TLObject {
    public var file: TLObject = InputPeerEmpty()  // InputFile
    public var fileName: String = ""
    public var mimeType: String = "audio/mpeg"

    public func getConstructorId(): UInt32 { return 0x831a83a2 }

    public func serialize(serializer: TLSerializer) {
        serializer.writeRawBytes(this.file.toBytes())
        serializer.writeString(this.fileName)
        serializer.writeString(this.mimeType)
    }
}

// ==================== In-App Purchase (payments.assignAppStoreTransaction) ====================

/**
 * inputStorePaymentPremiumSubscription#a6751e66 flags:# restore:flags.0?true upgrade:flags.1?true = InputStorePaymentPurpose
 * 用于 Premium 订阅、恢复购买、升级
 */
public class InputStorePaymentPremiumSubscription <: TLObject {
    public var restore: Bool = false
    public var upgrade: Bool = false

    public func getConstructorId(): UInt32 { return 0xa6751e66 }

    public func serialize(serializer: TLSerializer) {
        var flags: Int32 = 0
        if (this.restore) { flags = flags | 1 }
        if (this.upgrade) { flags = flags | 2 }
        serializer.writeInt32(flags)
    }
}

/**
 * payments.assignAppStoreTransaction#80ed747d receipt:bytes purpose:InputStorePaymentPurpose = Updates
 * 向 Telegram 服务器提交 App Store 收据
 */
public class PaymentsAssignAppStoreTransaction <: TLObject {
    public var receipt: Array<Byte> = Array<Byte>(0, repeat: 0)
    public var purpose: TLObject = InputStorePaymentPremiumSubscription()

    public func getConstructorId(): UInt32 { return 0x80ed747d }

    public func serialize(serializer: TLSerializer) {
        serializer.writeBytes(this.receipt)
        serializer.writeRawBytes(this.purpose.toBytes())
    }
}
