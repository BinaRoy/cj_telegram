package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.*
import std.collection.ArrayList
import std.collection.HashMap
import std.time.DateTime

/**
 * 真实联系人服务（Phase B + ContactList 增强）
 * 
 * 对应 TelegramHarmony RealContactService.ets
 * 使用 MTProto 获取真实联系人列表
 * 
 * 增强功能:
 * - 解析用户在线状态和最后上线时间
 * - 支持按名字或最后上线排序
 * - 格式化 "last seen" 显示文本
 */
private var _contactServiceInstance: Option<RealContactService> = None
// 全局刷新信号：AddContactPage 添加成功后设为 true，ContactListPage 检测到后刷新并清除
private var _contactsNeedRefresh: Bool = false

public func getRealContactService(): RealContactService {
    match (_contactServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = RealContactService()
            _contactServiceInstance = Some(inst)
            return inst
    }
}

/**
 * 标记联系人列表需要刷新（添加/删除联系人后调用）
 */
public func setContactsNeedRefresh(): Unit {
    _contactsNeedRefresh = true
}

/**
 * 检查并清除刷新标记（ContactListPage 轮询调用）
 */
public func checkAndClearContactsRefresh(): Bool {
    if (_contactsNeedRefresh) {
        _contactsNeedRefresh = false
        return true
    }
    return false
}

/**
 * 联系人显示数据
 */
public class ContactDisplayData {
    public var userId: Int64 = 0
    public var accessHash: Int64 = 0
    public var firstName: String = ""
    public var lastName: String = ""
    public var username: String = ""
    public var phone: String = ""
    public var isBot: Bool = false
    public var isSelf: Bool = false
    // 在线状态
    public var isOnline: Bool = false
    public var wasOnline: Int32 = 0    // Unix timestamp (秒)
    public var statusType: String = "empty"  // "online", "offline", "recently", "lastWeek", "lastMonth", "empty"
    // P5-6: 群组角色
    public var role: String = ""  // "creator", "admin", "bot", "" (member)
    
    public func getDisplayName(): String {
        var name = this.firstName
        if (this.lastName.size > 0) {
            name = name + " " + this.lastName
        }
        if (name.isEmpty()) {
            if (this.username.size > 0) {
                return "@" + this.username
            }
            return "User ${this.userId}"
        }
        return name
    }
    
    public func getInitial(): String {
        let name = this.getDisplayName()
        if (name.size > 0) {
            let runes = name.toRuneArray()
            if (runes.size > 0) {
                return runes[0].toString()
            }
        }
        return "?"
    }
    
    /**
     * 获取两个字母的首字母（用于头像），如 "YL", "P"
     */
    public func getAvatarInitials(): String {
        if (this.firstName.size > 0 && this.lastName.size > 0) {
            let fRunes = this.firstName.toRuneArray()
            let lRunes = this.lastName.toRuneArray()
            if (fRunes.size > 0 && lRunes.size > 0) {
                return fRunes[0].toString() + lRunes[0].toString()
            }
        }
        return this.getInitial()
    }
    
    /**
     * 获取格式化的 "last seen" 文本
     * 类似 iOS Telegram: "last seen 10 minutes ago", "last seen 01/27/26"
     */
    public func getLastSeenText(): String {
        if (this.isOnline) {
            return "online"
        }
        if (this.statusType == "recently") {
            return "last seen recently"
        }
        if (this.statusType == "lastWeek") {
            return "last seen within a week"
        }
        if (this.statusType == "lastMonth") {
            return "last seen within a month"
        }
        if (this.wasOnline > 0) {
            return formatLastSeen(this.wasOnline)
        }
        if (this.isBot) {
            return "bot"
        }
        return "last seen a long time ago"
    }
    
    /**
     * 获取排序用的 sortKey
     * 在线用户排最前，然后按最后在线时间降序
     */
    public func getSortKeyByLastSeen(): Int64 {
        if (this.isOnline) { return Int64(Int32.Max) }
        if (this.wasOnline > 0) { return Int64(this.wasOnline) }
        if (this.statusType == "recently") { return Int64(Int32.Max) - 1 }
        if (this.statusType == "lastWeek") { return Int64(Int32.Max) - 2 }
        if (this.statusType == "lastMonth") { return Int64(Int32.Max) - 3 }
        return 0
    }
}

/**
 * 格式化 "last seen" 时间文本
 * - 1小时内: "last seen X minutes ago"
 * - 24小时内: "last seen X hours ago"
 * - 7天内: "last seen yesterday" / "last seen X days ago"
 * - 更早: "last seen MM/DD/YY"
 */
func formatLastSeen(wasOnline: Int32): String {
    let nowMs = DateTime.now().toUnixTimeStamp().toMilliseconds()
    let nowSec = Int64(nowMs) / 1000
    let diff = nowSec - Int64(wasOnline)
    
    if (diff < 60) {
        return "last seen just now"
    }
    if (diff < 3600) {
        let mins = diff / 60
        if (mins == 1) {
            return "last seen 1 minute ago"
        }
        return "last seen ${mins} minutes ago"
    }
    if (diff < 86400) {
        let hours = diff / 3600
        if (hours == 1) {
            return "last seen 1 hour ago"
        }
        return "last seen ${hours} hours ago"
    }
    if (diff < 172800) {
        return "last seen yesterday"
    }
    if (diff < 604800) {
        let days = diff / 86400
        return "last seen ${days} days ago"
    }
    // 超过7天，显示日期 MM/DD/YY
    let timestamp = Int64(wasOnline)
    let month = getMonthFromTimestamp(timestamp)
    let day = getDayFromTimestamp(timestamp)
    let year = getYearFromTimestamp(timestamp) % 100
    let monthStr = if (month < 10) { "0${month}" } else { "${month}" }
    let dayStr = if (day < 10) { "0${day}" } else { "${day}" }
    let yearStr = if (year < 10) { "0${year}" } else { "${year}" }
    return "last seen ${monthStr}/${dayStr}/${yearStr}"
}

/**
 * 从 Unix 时间戳计算月份 (1-12)
 * 简化实现，不处理闰年精确计算
 */
func getMonthFromTimestamp(ts: Int64): Int64 {
    // 使用简单的日期计算
    let days = ts / 86400 + 719468  // 从公元0年开始的天数
    let era = (if (days >= 0) { days } else { days - 146096 }) / 146097
    let doe = days - era * 146097
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    let mp = (5 * doy + 2) / 153
    let m = mp + (if (mp < 10) { Int64(3) } else { Int64(-9) })
    return m
}

/**
 * 从 Unix 时间戳计算日 (1-31)
 */
func getDayFromTimestamp(ts: Int64): Int64 {
    let days = ts / 86400 + 719468
    let era = (if (days >= 0) { days } else { days - 146096 }) / 146097
    let doe = days - era * 146097
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    let mp = (5 * doy + 2) / 153
    let d = doy - (153 * mp + 2) / 5 + 1
    return d
}

/**
 * 从 Unix 时间戳计算年份
 */
func getYearFromTimestamp(ts: Int64): Int64 {
    let days = ts / 86400 + 719468
    let era = (if (days >= 0) { days } else { days - 146096 }) / 146097
    let doe = days - era * 146097
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
    let y = yoe + era * 400
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
    let mp = (5 * doy + 2) / 153
    let adjustedY = y + (if (mp >= 10) { Int64(1) } else { Int64(0) })
    return adjustedY
}

/**
 * 屏蔽用户显示数据 (Phase P4-3)
 */
public class BlockedUserDisplayData {
    public var userId: Int64 = 0
    public var accessHash: Int64 = 0
    public var firstName: String = ""
    public var lastName: String = ""
    public var username: String = ""
    public var blockedDate: Int32 = 0

    public func getDisplayName(): String {
        var name = this.firstName
        if (this.lastName.size > 0) {
            name = name + " " + this.lastName
        }
        if (name.isEmpty()) {
            if (this.username.size > 0) {
                return "@" + this.username
            }
            return "User ${this.userId}"
        }
        return name
    }

    public func getInitial(): String {
        let name = this.getDisplayName()
        if (name.size > 0) {
            let runes = name.toRuneArray()
            if (runes.size > 0) {
                return runes[0].toString()
            }
        }
        return "?"
    }

    public func getBlockedDateText(): String {
        if (this.blockedDate <= 0) {
            return ""
        }
        return "blocked " + formatLastSeen(this.blockedDate).replace("last seen ", "")
    }
}

/**
 * BlockedUserEntry：用于 ForEach 的 ToString 包装
 */
public class BlockedUserEntry <: ToString {
    public let data: BlockedUserDisplayData

    public init(data: BlockedUserDisplayData) {
        this.data = data
    }

    public func toString(): String {
        return "blocked_${this.data.userId}_${this.data.firstName}"
    }
}

/**
 * 排序方式枚举
 */
public enum ContactSortMode {
    | ByName        // 按名字字母排序
    | ByLastSeen    // 按最后在线时间排序
}

/**
 * 对联系人列表排序
 */
public func sortContacts(contacts: ArrayList<ContactDisplayData>, mode: ContactSortMode): ArrayList<ContactDisplayData> {
    let arr = contacts.toArray()
    let sorted = ArrayList<ContactDisplayData>()
    
    // 简单选择排序
    let used = Array<Bool>(arr.size, repeat: false)
    
    var i: Int64 = 0
    while (i < arr.size) {
        var bestIdx: Int64 = -1
        var j: Int64 = 0
        while (j < arr.size) {
            if (!used[j]) {
                if (bestIdx < 0) {
                    bestIdx = j
                } else {
                    let better = match (mode) {
                        case ByName => compareNames(arr[j].getDisplayName(), arr[bestIdx].getDisplayName()) < 0
                        case ByLastSeen => arr[j].getSortKeyByLastSeen() > arr[bestIdx].getSortKeyByLastSeen()
                    }
                    if (better) {
                        bestIdx = j
                    }
                }
            }
            j = j + 1
        }
        if (bestIdx >= 0) {
            used[bestIdx] = true
            sorted.add(arr[bestIdx])
        }
        i = i + 1
    }
    return sorted
}

/**
 * 联系人分组（按首字母 A-Z，用于姓名索引分区）
 */
public class ContactSection {
    public var letter: String = ""
    public var contacts: ArrayList<ContactDisplayData> = ArrayList<ContactDisplayData>()

    public init(letter: String, contacts: ArrayList<ContactDisplayData>) {
        this.letter = letter
        this.contacts = contacts
    }
}

/**
 * 将联系人按首字母分组，用于姓名索引分区显示
 * 仅当 sortMode 为 ByName 时使用
 */
public func buildContactsGroupedBySection(contacts: ArrayList<ContactDisplayData>): ArrayList<ContactSection> {
    let sorted = sortContacts(contacts, ContactSortMode.ByName)
    let sections = ArrayList<ContactSection>()
    var currentLetter: String = ""
    var currentList = ArrayList<ContactDisplayData>()

    for (c in sorted) {
        let initial = c.getInitial()
        let letter = if (initial.size > 0) {
            let runes = initial.toRuneArray()
            let code = Int64(UInt32(runes[0]))
            if (code >= 65 && code <= 90) { initial }
            else if (code >= 97 && code <= 122) { initial.toAsciiUpper() }
            else if (code >= 48 && code <= 57) { "#" }
            else { "#" }
        } else { "#" }

        if (letter != currentLetter) {
            if (currentList.size > 0) {
                sections.add(ContactSection(currentLetter, currentList))
            }
            currentLetter = letter
            currentList = ArrayList<ContactDisplayData>()
        }
        currentList.add(c)
    }
    if (currentList.size > 0) {
        sections.add(ContactSection(currentLetter, currentList))
    }
    return sections
}

/**
 * 获取 Telegram 邀请链接（用于 Invite Friends 分享）
 */
public func getInviteLinkUrl(): String {
    return "https://t.me"
}

/**
 * 简单字符串比较（按字典序）
 * 返回 <0 表示 a < b, 0 表示 a == b, >0 表示 a > b
 */
func compareNames(a: String, b: String): Int64 {
    let aRunes = a.toRuneArray()
    let bRunes = b.toRuneArray()
    let minLen = if (aRunes.size < bRunes.size) { aRunes.size } else { bRunes.size }
    var i: Int64 = 0
    while (i < minLen) {
        let aVal = Int64(UInt32(aRunes[i]))
        let bVal = Int64(UInt32(bRunes[i]))
        // 转小写用于比较 (简单的 ASCII 处理)
        let aLower = if (aVal >= 65 && aVal <= 90) { aVal + 32 } else { aVal }
        let bLower = if (bVal >= 65 && bVal <= 90) { bVal + 32 } else { bVal }
        if (aLower != bLower) {
            return aLower - bLower
        }
        i = i + 1
    }
    return aRunes.size - bRunes.size
}

public class RealContactService {
    
    /**
     * 获取联系人列表
     */
    public func getContacts(): ArrayList<ContactDisplayData> {
        Hilog.info(0, "CjTelegram", "[RealContactService] getContacts")
        let client = getMTProtoClient()
        
        let req = ContactsGetContacts()
        req.hash = 0  // 首次加载，不用 hash
        
        let responseData = client.sendRequest(req.toBytes())
        
        if (responseData.size == 0) {
            Hilog.info(0, "CjTelegram", "[RealContactService] getContacts: empty response")
            return ArrayList<ContactDisplayData>()
        }
        
        // 检查 RPC 错误
        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                let errorCode = checkD.readInt32()
                let errorMessage = checkD.readString()
                Hilog.info(0, "CjTelegram", "[RealContactService] getContacts RPC Error: ${errorCode} - ${errorMessage}")
                return ArrayList<ContactDisplayData>()
            }
        }
        
        let response = ContactsContactsResponse.deserialize(responseData)
        
        // 构建用户 map + 缓存到 UserPhotoService (Phase L4)
        let userMap = HashMap<Int64, UserResponse>()
        let photoService = getUserPhotoService()
        for (user in response.users) {
            userMap[user.id] = user
            photoService.cacheUser(user)
        }
        
        // 转换为显示数据
        let contacts = ArrayList<ContactDisplayData>()
        let msgService = getRealMessageService()
        
        for (userId in response.contactUserIds) {
            if (userMap.contains(userId)) {
                let user = userMap[userId]
                // 跳过自己和机器人
                if (user.isSelf) { continue }
                
                let contact = ContactDisplayData()
                contact.userId = user.id
                contact.accessHash = user.accessHash
                contact.firstName = user.firstName
                contact.lastName = user.lastName
                contact.username = user.username
                contact.phone = user.phone
                contact.isBot = user.isBot
                // 填充在线状态
                contact.isOnline = user.isOnline
                contact.wasOnline = user.wasOnline
                contact.statusType = user.statusType
                
                // 缓存 accessHash
                if (user.accessHash != 0) {
                    msgService.cacheUserAccessHash(user.id, user.accessHash)
                }
                
                contacts.add(contact)
            }
        }
        
        Hilog.info(0, "CjTelegram", "[RealContactService] getContacts: ${contacts.size} contacts")
        return contacts
    }
    
    /**
     * 搜索联系人
     */
    public func searchContacts(query: String, limit!: Int32 = 20): ArrayList<ContactDisplayData> {
        Hilog.info(0, "CjTelegram", "[RealContactService] searchContacts: q='${query}'")
        let client = getMTProtoClient()
        
        let req = ContactsSearch()
        req.q = query
        req.limit = limit
        
        let responseData = client.sendRequest(req.toBytes())
        
        if (responseData.size == 0) {
            return ArrayList<ContactDisplayData>()
        }
        
        // 检查 RPC 错误
        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                let errorCode = checkD.readInt32()
                let errorMessage = checkD.readString()
                Hilog.info(0, "CjTelegram", "[RealContactService] searchContacts RPC Error: ${errorCode} - ${errorMessage}")
                return ArrayList<ContactDisplayData>()
            }
        }
        
        let response = ContactsFoundResponse.deserialize(responseData)
        let contacts = ArrayList<ContactDisplayData>()
        let msgService = getRealMessageService()
        
        for (user in response.users) {
            if (user.isSelf || user.isEmpty) { continue }
            let contact = ContactDisplayData()
            contact.userId = user.id
            contact.accessHash = user.accessHash
            contact.firstName = user.firstName
            contact.lastName = user.lastName
            contact.username = user.username
            contact.phone = user.phone
            contact.isBot = user.isBot
            contact.isOnline = user.isOnline
            contact.wasOnline = user.wasOnline
            contact.statusType = user.statusType
            
            if (user.accessHash != 0) {
                msgService.cacheUserAccessHash(user.id, user.accessHash)
            }
            
            contacts.add(contact)
        }
        
        return contacts
    }
    
    /**
     * 通过用户名解析用户
     */
    public func resolveUsername(username: String): Option<ContactDisplayData> {
        Hilog.info(0, "CjTelegram", "[RealContactService] resolveUsername: ${username}")
        let client = getMTProtoClient()
        
        let req = ContactsResolveUsername()
        req.username = username
        
        let responseData = client.sendRequest(req.toBytes())
        
        if (responseData.size == 0) {
            return None
        }
        
        // 检查 RPC 错误
        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                return None
            }
        }
        
        let response = ContactsResolvedPeerResponse.deserialize(responseData)
        let msgService = getRealMessageService()
        
        for (user in response.users) {
            if (user.id == response.peer.id) {
                let contact = ContactDisplayData()
                contact.userId = user.id
                contact.accessHash = user.accessHash
                contact.firstName = user.firstName
                contact.lastName = user.lastName
                contact.username = user.username
                contact.phone = user.phone
                
                if (user.accessHash != 0) {
                    msgService.cacheUserAccessHash(user.id, user.accessHash)
                }
                
                return Some(contact)
            }
        }
        
        return None
    }
    
    /**
     * 通过手机号导入联系人（查找 Telegram 用户）
     * 返回找到的用户信息（如果该手机号已注册 Telegram）
     */
    public func importContact(phone: String, firstName: String, lastName: String): Option<ContactDisplayData> {
        Hilog.info(0, "CjTelegram", "[RealContactService] importContact: phone='${phone}', name='${firstName} ${lastName}'")
        let client = getMTProtoClient()
        
        let contact = InputPhoneContact()
        contact.clientId = 1
        contact.phone = phone
        contact.firstName = firstName
        contact.lastName = lastName
        
        let req = ContactsImportContacts()
        req.contacts.add(contact)
        
        let responseData = client.sendRequest(req.toBytes())
        
        if (responseData.size == 0) {
            Hilog.info(0, "CjTelegram", "[RealContactService] importContact: empty response")
            return None
        }
        
        // 检查 RPC 错误
        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                let errorCode = checkD.readInt32()
                let errorMessage = checkD.readString()
                Hilog.info(0, "CjTelegram", "[RealContactService] importContact RPC Error: ${errorCode} - ${errorMessage}")
                return None
            }
        }
        
        let response = ContactsImportedContactsResponse.deserialize(responseData)
        let msgService = getRealMessageService()
        
        if (response.users.size > 0) {
            let user = response.users[0]
            let contactData = ContactDisplayData()
            contactData.userId = user.id
            contactData.accessHash = user.accessHash
            contactData.firstName = user.firstName
            contactData.lastName = user.lastName
            contactData.username = user.username
            contactData.phone = user.phone
            
            if (user.accessHash != 0) {
                msgService.cacheUserAccessHash(user.id, user.accessHash)
            }
            
            Hilog.info(0, "CjTelegram", "[RealContactService] importContact: found user id=${user.id}, name='${user.firstName}'")
            return Some(contactData)
        }
        
        Hilog.info(0, "CjTelegram", "[RealContactService] importContact: phone not registered on Telegram")
        return None
    }
    
    /**
     * 将用户添加为联系人
     * 使用 contacts.addContact API
     */
    public func addContact(userId: Int64, accessHash: Int64, firstName: String, lastName: String, phone: String): Bool {
        Hilog.info(0, "CjTelegram", "[RealContactService] addContact: userId=${userId}")
        let client = getMTProtoClient()
        
        let req = ContactsAddContact()
        let inputUser = InputUser()
        inputUser.userId = userId
        inputUser.accessHash = accessHash
        req.id = inputUser
        req.firstName = firstName
        req.lastName = lastName
        req.phone = phone
        
        let responseData = client.sendRequest(req.toBytes())
        
        if (responseData.size == 0) {
            return false
        }
        
        // 检查 RPC 错误
        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                let errorCode = checkD.readInt32()
                let errorMessage = checkD.readString()
                Hilog.info(0, "CjTelegram", "[RealContactService] addContact RPC Error: ${errorCode} - ${errorMessage}")
                return false
            }
        }
        
        Hilog.info(0, "CjTelegram", "[RealContactService] addContact: success")
        return true
    }
    
    // ==================== Phase P4-3: 黑名单管理 ====================

    /**
     * 获取屏蔽用户列表
     * 调用 contacts.getBlocked (0x9a868f80)
     * 返回 BlockedUserDisplayData 列表 (userId, name, date)
     */
    public func getBlockedUsers(): ArrayList<BlockedUserDisplayData> {
        Hilog.info(0, "CjTelegram", "[RealContactService] getBlockedUsers")
        let client = getMTProtoClient()

        let req = ContactsGetBlocked()
        req.offset = 0
        req.limit = 100

        let responseData = client.sendRequest(req.toBytes())
        let result = ArrayList<BlockedUserDisplayData>()

        if (responseData.size == 0) {
            Hilog.info(0, "CjTelegram", "[RealContactService] getBlockedUsers: empty response")
            return result
        }

        // 检查 RPC 错误
        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                let errorCode = checkD.readInt32()
                let errorMessage = checkD.readString()
                Hilog.info(0, "CjTelegram", "[RealContactService] getBlockedUsers RPC Error: ${errorCode} - ${errorMessage}")
                return result
            }
        }

        let response = ContactsBlockedResponse.deserialize(responseData)

        // 构建 userId → UserResponse 映射
        let userMap = HashMap<Int64, UserResponse>()
        let msgService = getRealMessageService()
        for (user in response.users) {
            userMap[user.id] = user
            if (user.accessHash != 0) {
                msgService.cacheUserAccessHash(user.id, user.accessHash)
            }
        }

        // 将 blocked entries 与 user 数据合并
        for (entry in response.blocked) {
            let data = BlockedUserDisplayData()
            data.userId = entry.peerId
            data.blockedDate = entry.date
            if (userMap.contains(entry.peerId)) {
                let user = userMap[entry.peerId]
                data.accessHash = user.accessHash
                data.firstName = user.firstName
                data.lastName = user.lastName
                data.username = user.username
            }
            result.add(data)
        }

        Hilog.info(0, "CjTelegram", "[RealContactService] getBlockedUsers: ${result.size} blocked users")
        return result
    }

    /**
     * 解除屏蔽
     * 调用 contacts.unblock (0xb550d328)
     */
    public func unblockUser(userId: Int64, accessHash: Int64): Bool {
        Hilog.info(0, "CjTelegram", "[RealContactService] unblockUser: ${userId}")
        let client = getMTProtoClient()

        let peer = InputPeerUser()
        peer.userId = userId
        peer.accessHash = accessHash

        let req = ContactsUnblock()
        req.id = peer

        let responseData = client.sendRequest(req.toBytes())

        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                let errorCode = checkD.readInt32()
                let errorMessage = checkD.readString()
                Hilog.info(0, "CjTelegram", "[RealContactService] unblockUser RPC Error: ${errorCode} - ${errorMessage}")
                return false
            }
        }

        Hilog.info(0, "CjTelegram", "[RealContactService] unblockUser: success")
        return true
    }

    /**
     * Phase P5-2: 删除联系人 contacts.deleteContacts
     */
    public func deleteContact(userId: Int64, accessHash: Int64): Bool {
        Hilog.info(0, "CjTelegram", "[RealContactService] deleteContact: userId=${userId}")
        let client = getMTProtoClient()

        let inputUser = InputUser()
        inputUser.userId = userId
        inputUser.accessHash = accessHash

        let req = ContactsDeleteContacts()
        req.idList.add(inputUser)

        let responseData = client.sendRequest(req.toBytes())
        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == 0x2144ca19) {
                let errorCode = checkD.readInt32()
                let errorMessage = checkD.readString()
                Hilog.info(0, "CjTelegram", "[RealContactService] deleteContact RPC Error: ${errorCode} - ${errorMessage}")
                return false
            }
        }

        Hilog.info(0, "CjTelegram", "[RealContactService] deleteContact: success")
        return true
    }

    /**
     * 创建群组
     */
    public func createGroup(title: String, memberIds: ArrayList<Int64>): Bool {
        Hilog.info(0, "CjTelegram", "[RealContactService] createGroup: title='${title}', members=${memberIds.size}")
        let client = getMTProtoClient()
        let msgService = getRealMessageService()
        
        let req = MessagesCreateChat()
        req.title = title
        
        let users = ArrayList<TLObject>()
        for (userId in memberIds) {
            let inputUser = InputPeerUser()
            inputUser.userId = userId
            // 从 RealMessageService 获取 accessHash
            // Note: InputPeerUser 用于此处
            users.add(inputUser)
        }
        req.users = users
        
        let responseData = client.sendRequest(req.toBytes())
        
        if (responseData.size == 0) {
            return false
        }
        
        // 检查 RPC 错误
        if (responseData.size >= 4) {
            let checkD = TLDeserializer(responseData)
            let checkConstructor = checkD.readUInt32()
            if (checkConstructor == TLConstructors.RPC_ERROR || checkConstructor == 0x2144ca19) {
                let errorCode = checkD.readInt32()
                let errorMessage = checkD.readString()
                Hilog.info(0, "CjTelegram", "[RealContactService] createGroup RPC Error: ${errorCode} - ${errorMessage}")
                return false
            }
        }
        
        Hilog.info(0, "CjTelegram", "[RealContactService] createGroup: success")
        return true
    }
}

/**
 * 联系人列表显示项（分区头 或 联系人），实现 ToString 供 ForEach keying
 */
public class ContactListDisplayItem <: ToString {
    public var isSection: Bool = false
    public var sectionLetter: String = ""
    public var contact: Option<ContactDisplayData> = None

    public static func section(letter: String): ContactListDisplayItem {
        let item = ContactListDisplayItem()
        item.isSection = true
        item.sectionLetter = letter
        return item
    }

    public static func fromContact(c: ContactDisplayData): ContactListDisplayItem {
        let item = ContactListDisplayItem()
        item.isSection = false
        item.contact = Some(c)
        return item
    }

    public func toString(): String {
        if (this.isSection) {
            return "section_${this.sectionLetter}"
        }
        match (this.contact) {
            case Some(c) => return "contact_${c.userId}_${c.firstName}"
            case None => return "empty"
        }
    }
}

/**
 * 将分组后的联系人展平为列表项（分区头 + 联系人交替）
 */
public func flattenContactSections(sections: ArrayList<ContactSection>): ArrayList<ContactListDisplayItem> {
    let result = ArrayList<ContactListDisplayItem>()
    for (sec in sections) {
        result.add(ContactListDisplayItem.section(sec.letter))
        for (c in sec.contacts) {
            result.add(ContactListDisplayItem.fromContact(c))
        }
    }
    return result
}

/**
 * ContactEntry：ContactDisplayData 的轻量包装，实现 ToString 接口
 * 
 * 为什么需要？（与 ChatEntry / MessageEntry 相同原因）
 * - ForEach 默认 keyGenerator（来自 arkui/custom_view.cj）：
 *     case realDataStr: ToString => idx.toString() + "_" + realDataStr.toString()
 *     case _ => idx.toString()    ← 不实现 ToString 时只用 index 作 key
 * - 只用 index 作 key → 排序/搜索后列表变化但 key 相同 → 组件复用不更新
 * 
 * ContactEntry 实现 ToString，toString() 包含 userId + 名字 + 状态，
 * 使 ForEach 在排序/搜索/状态变化时生成不同的 key → 销毁旧组件 → 创建新组件 → UI 正确更新
 */
public class ContactEntry <: ToString {
    public let contact: ContactDisplayData

    public init(contact: ContactDisplayData) {
        this.contact = contact
    }

    public func toString(): String {
        return "${this.contact.userId}_${this.contact.firstName}_${this.contact.lastName}_${this.contact.statusType}"
    }
}
