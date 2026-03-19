package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import kit.CoreFileKit.*
import ohos_app_cangjie_entry.core.mtproto.*
import std.collection.HashMap
import std.collection.ArrayList
import stdx.encoding.base64.*

/**
 * UserPhotoService — 用户头像服务 (Phase L1)
 * 
 * 对应 TelegramHarmony UserPhotoService.ets (316 行)
 * 
 * 功能:
 * - 缓存用户 UserResponse（含 strippedThumb）
 * - 解码 strippedThumb 为 JPEG data URL
 * - 提供 getUserPhotoPath(userId) 返回 data:image/jpeg;base64,... URL
 * - 纯内存缓存
 * 
 * Telegram stripped thumbnail 格式:
 * - Byte 0: 版本号 (0x01)
 * - Byte 1: 宽度
 * - Byte 2: 高度
 * - 剩余: JPEG scan data (插入标准 JPEG header/footer)
 */
private var _userPhotoServiceInstance: Option<UserPhotoService> = None

public func getUserPhotoService(): UserPhotoService {
    match (_userPhotoServiceInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = UserPhotoService()
            _userPhotoServiceInstance = Some(inst)
            return inst
    }
}

public class UserPhotoService {
    private var userCache = HashMap<Int64, UserResponse>()
    private var photoPathCache = HashMap<Int64, String>()
    private var fullPhotoRequested = HashMap<Int64, Bool>()
    private var photoReadyCallbacks = ArrayList<(Int64, String) -> Unit>()

    public func cacheUser(user: UserResponse): Unit {
        this.userCache[user.id] = user
    }

    public func cacheUsers(users: ArrayList<UserResponse>): Unit {
        for (user in users) {
            this.userCache[user.id] = user
        }
        Hilog.info(0, "CjTelegram", "[UserPhotoService] Cached ${users.size} users")
    }

    public func getCachedUser(userId: Int64): Option<UserResponse> {
        if (this.userCache.contains(userId)) {
            return Some(this.userCache[userId])
        }
        return None
    }

    /**
     * 注册头像就绪回调，下载完成时通知 UI 层刷新
     */
    public func addPhotoReadyCallback(callback: (Int64, String) -> Unit): Unit {
        this.photoReadyCallbacks.add(callback)
    }

    /**
     * 获取用户头像的 data URL
     * 
     * 优先级：磁盘缓存全量头像 > 内存缓存 > strippedThumb 生成
     */
    public func getUserPhotoPath(userId: Int64): String {
        if (this.photoPathCache.contains(userId)) {
            let cached = this.photoPathCache[userId]
            return cached
        }

        let diskUrl = loadFullPhotoFromDisk(userId)
        if (diskUrl.size > 0) {
            this.photoPathCache[userId] = diskUrl
            Hilog.info(0, "CjTelegram", "[AVT] path(${userId}): diskCache")
            return diskUrl
        }

        let inCache = this.userCache.contains(userId)
        if (inCache) {
            let user = this.userCache[userId]
            if (user.hasPhoto && user.strippedThumb.size > 0) {
                let jpegData = decodeStrippedThumb(user.strippedThumb)
                if (jpegData.size > 0) {
                    let b64 = toBase64String(jpegData)
                    let dataUrl = "data:image/jpeg;base64," + b64
                    this.photoPathCache[userId] = dataUrl
                    return dataUrl
                }
            }
        }

        return ""
    }

    /**
     * 异步下载用户全量头像并缓存到磁盘
     * 下载完成后通过 photoReadyCallbacks 通知 UI
     */
    public func requestFullPhotoDownload(userId: Int64): Unit {
        if (this.fullPhotoRequested.contains(userId)) {
            return
        }
        if (!this.userCache.contains(userId)) {
            return
        }
        let user = this.userCache[userId]
        if (!user.hasPhoto || user.photoId == 0) {
            return
        }

        let diskUrl = loadFullPhotoFromDisk(userId)
        if (diskUrl.size > 0) {
            return
        }

        this.fullPhotoRequested[userId] = true

        let userIdCopy = userId
        let accessHashCopy = user.accessHash
        let photoIdCopy = user.photoId
        let dcIdCopy = user.photoDcId

        spawn {
            try {
                Hilog.info(0, "CjTelegram", "[AVT] fullDownload(${userIdCopy}): start photoId=${photoIdCopy} dc=${dcIdCopy}")
                let downloadService = getFileDownloadService()
                let photoBytes = downloadService.downloadUserPhoto(
                    userIdCopy,
                    accessHashCopy,
                    photoIdCopy,
                    dcIdCopy
                )
                if (photoBytes.size > 0) {
                    saveFullPhotoToDisk(userIdCopy, photoBytes)
                    let b64 = toBase64String(photoBytes)
                    let dataUrl = "data:image/jpeg;base64," + b64
                    getUserPhotoService().onFullPhotoReady(userIdCopy, dataUrl)
                    Hilog.info(0, "CjTelegram", "[AVT] fullDownload(${userIdCopy}): done ${photoBytes.size} bytes")
                } else {
                    Hilog.info(0, "CjTelegram", "[AVT] fullDownload(${userIdCopy}): empty response")
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[AVT] fullDownload(${userIdCopy}): error")
            }
        }
    }

    /**
     * 全量头像下载完成后更新缓存并通知 UI
     */
    public func onFullPhotoReady(userId: Int64, dataUrl: String): Unit {
        this.photoPathCache[userId] = dataUrl
        for (cb in this.photoReadyCallbacks) {
            try {
                cb(userId, dataUrl)
            } catch (_e: Exception) {}
        }
    }

    /**
     * 批量请求全量头像下载
     */
    public func requestFullPhotosForUsers(userIds: ArrayList<Int64>): Unit {
        var requested: Int64 = 0
        for (userId in userIds) {
            if (this.userCache.contains(userId)) {
                let user = this.userCache[userId]
                if (user.hasPhoto && user.photoId != 0) {
                    this.requestFullPhotoDownload(userId)
                    requested += 1
                }
            }
        }
        if (requested > 0) {
            Hilog.info(0, "CjTelegram", "[AVT] requestFullPhotos: ${requested} downloads queued")
        }
    }

    public func loadAvatarsForUserIds(userIds: ArrayList<Int64>): Unit {
        var loaded: Int64 = 0
        for (userId in userIds) {
            let path = this.getUserPhotoPath(userId)
            if (path.size > 0) {
                loaded += 1
            }
        }
        Hilog.info(0, "CjTelegram", "[UserPhotoService] Loaded ${loaded}/${userIds.size} avatars")
    }

    public func setUserPhotoPath(userId: Int64, path: String): Unit {
        this.photoPathCache[userId] = path
    }

    public func clearUserPhoto(userId: Int64): Unit {
        if (this.photoPathCache.contains(userId)) {
            this.photoPathCache.remove(userId)
        }
        if (this.fullPhotoRequested.contains(userId)) {
            this.fullPhotoRequested.remove(userId)
        }
    }

    public func clearCache(): Unit {
        this.userCache = HashMap<Int64, UserResponse>()
        this.photoPathCache = HashMap<Int64, String>()
        this.fullPhotoRequested = HashMap<Int64, Bool>()
        Hilog.info(0, "CjTelegram", "[UserPhotoService] Cache cleared")
    }

    public func clearDiskCache(): Unit {
        let filesDir = getAppFilesDir()
        if (filesDir.size > 0) {
            let avatarDir = filesDir + "/avatars"
            try { FileIo.rmdir(avatarDir) } catch (_e: Exception) {}
            let fullDir = filesDir + "/avatars_full"
            try { FileIo.rmdir(fullDir) } catch (_e: Exception) {}
            Hilog.info(0, "CjTelegram", "[UserPhotoService] Disk avatar cache cleared")
        }
    }

    public func getCacheStats(): (Int64, Int64) {
        return (Int64(this.userCache.size), Int64(this.photoPathCache.size))
    }
}

func getAvatarFullDir(): String {
    let filesDir = getAppFilesDir()
    if (filesDir.size == 0) { return "" }
    let dir = filesDir + "/avatars_full"
    try {
        if (!FileIo.access(dir)) {
            FileIo.mkdir(dir)
        }
    } catch (_e: Exception) {
        try { FileIo.mkdir(dir) } catch (_e2: Exception) {}
    }
    return dir
}

func loadFullPhotoFromDisk(userId: Int64): String {
    let dir = getAvatarFullDir()
    if (dir.size == 0) { return "" }
    let filePath = dir + "/" + userId.toString() + ".jpg"
    try {
        if (FileIo.access(filePath)) {
            let stat = FileIo.stat(filePath)
            if (stat.size > 100) {
                return "file://" + filePath
            }
        }
    } catch (_e: Exception) {}
    return ""
}

func saveFullPhotoToDisk(userId: Int64, data: Array<Byte>): Unit {
    let dir = getAvatarFullDir()
    if (dir.size == 0) { return }
    let filePath = dir + "/" + userId.toString() + ".jpg"
    try {
        let fd = FileIo.open(filePath, mode: 0o1101)
        FileIo.write(fd.fd, data)
        FileIo.close(fd)
    } catch (_e: Exception) {
        Hilog.info(0, "CjTelegram", "[AVT] saveFullPhoto(${userId}): write error")
    }
}

func byteHex(data: Array<Byte>, idx: Int64): String {
    if (idx < 0 || idx >= data.size) { return "??" }
    let b = Int64(data[idx])
    let hexChars = "0123456789ABCDEF"
    let hexRunes = hexChars.toRuneArray()
    let hi = hexRunes[(b >> 4) & 0xF]
    let lo = hexRunes[b & 0xF]
    return String(hi) + String(lo)
}

func decodeStrippedThumb(data: Array<Byte>): Array<Byte> {
    if (data.size < 3) {
        return Array<Byte>(0, repeat: 0)
    }

    let version = data[0]
    if (version != 1) {
        Hilog.info(0, "CjTelegram", "[AVT] Unknown stripped thumb version: ${version}")
        return Array<Byte>(0, repeat: 0)
    }

    let header = getTinyThumbnailHeader()
    let footer = getTinyThumbnailFooter()

    let width = data[1]
    let height = data[2]
    Hilog.info(0, "CjTelegram", "[AVT] decode: w=${Int64(width)} h=${Int64(height)} headerSz=${header.size} scanSz=${data.size - 3}")

    let scanData = Array<Byte>(data.size - 3, { i: Int64 => data[i + 3] })

    var headerCopy = Array<Byte>(header.size, { i: Int64 => header[i] })

    // 动态查找 SOF0 标记 (FF C0) 并写入宽高
    var sof0Set = false
    for (i in 0..(headerCopy.size - 9)) {
        if (headerCopy[i] == UInt8(0xFF) && headerCopy[i + 1] == UInt8(0xC0)) {
            // SOF0: FF C0 <len 2B> <precision 1B> <height 2B> <width 2B>
            headerCopy[i + 5] = UInt8(0)
            headerCopy[i + 6] = height
            headerCopy[i + 7] = UInt8(0)
            headerCopy[i + 8] = width
            Hilog.info(0, "CjTelegram", "[AVT] SOF0 found at ${i}, set h=${Int64(height)} w=${Int64(width)}")
            sof0Set = true
            break
        }
    }
    if (!sof0Set) {
        Hilog.info(0, "CjTelegram", "[AVT] WARNING: SOF0 not found in header!")
    }

    let totalSize = headerCopy.size + scanData.size + footer.size
    let result = Array<Byte>(totalSize, repeat: 0)
    var offset: Int64 = 0

    for (i in 0..headerCopy.size) {
        result[offset] = headerCopy[i]
        offset += 1
    }
    for (i in 0..scanData.size) {
        result[offset] = scanData[i]
        offset += 1
    }
    for (i in 0..footer.size) {
        result[offset] = footer[i]
        offset += 1
    }

    return result
}

/**
 * Telegram tiny thumbnail JPEG header (623 bytes)
 * 
 * 直接使用 iOS TinyThumbnail.swift 的 base64 编码
 * 避免 hexToBytes 在仓颉中丢字节的问题
 */
func getTinyThumbnailHeader(): Array<Byte> {
    let b64 = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDACgcHiMeGSgjISMtKygwPGRBPDc3PHtYXUlk" +
        "kYCZlo+AjIqgtObDoKrarYqMyP/L2u71////m8H////6/+b9//j/2wBDASstLTw1PHZBQXb4pYyl" +
        "+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj4+Pj/" +
        "wAARCAAAAAADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAA" +
        "AgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcY" +
        "GRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKT" +
        "lJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP0" +
        "9fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQA" +
        "AQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2" +
        "Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOk" +
        "paanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMB" +
        "AAIRAxEAPwA="
    match (fromBase64String(b64)) {
        case Some(bytes) => return bytes
        case None =>
            Hilog.info(0, "CjTelegram", "[AVT] FATAL: base64 decode header failed")
            return Array<Byte>(0, repeat: 0)
    }
}

func getTinyThumbnailFooter(): Array<Byte> {
    return Array<Byte>(2, { i: Int64 =>
        if (i == 0) { UInt8(0xFF) } else { UInt8(0xD9) }
    })
}
