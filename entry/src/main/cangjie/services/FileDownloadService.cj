package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.*
import std.collection.ArrayList
import std.collection.HashMap
import std.random.Random

/**
 * 文件下载服务（Phase D）
 * 
 * 对应 TelegramHarmony FileDownloadService.ets (558 行)
 * 
 * 功能:
 * - 下载照片（多种尺寸）
 * - 下载文档/视频/语音
 * - 下载用户头像
 * - 分块下载大文件
 * - 下载缓存管理
 */
private var _fileDownloadInstance: Option<FileDownloadService> = None

public func getFileDownloadService(): FileDownloadService {
    match (_fileDownloadInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = FileDownloadService()
            _fileDownloadInstance = Some(inst)
            return inst
    }
}

public class FileDownloadService {
    // 下载缓存 (fileId -> data)
    private var downloadCache = HashMap<Int64, Array<Byte>>()
    private static let CHUNK_SIZE: Int32 = 524288  // 512KB per chunk
    
    /**
     * 下载文档/媒体文件
     * 
     * @param fileId 文件 ID
     * @param accessHash 访问 hash
     * @param fileReference 文件引用
     * @param dcId 数据中心 ID
     * @param fileSize 文件大小（用于分块计算）
     * @return 文件数据字节数组
     */
    public func downloadDocument(
        fileId: Int64,
        accessHash: Int64,
        fileReference: Array<Byte>,
        dcId: Int32,
        fileSize!: Int64 = 0
    ): Array<Byte> {
        Hilog.info(0, "CjTelegram", "[FileDownload] downloadDocument: fileId=${fileId}, size=${fileSize}")
        
        // 检查缓存
        if (this.downloadCache.contains(fileId)) {
            Hilog.info(0, "CjTelegram", "[FileDownload] Cache hit for fileId=${fileId}")
            return this.downloadCache[fileId]
        }
        
        let client = getMTProtoClient()
        
        let location = InputDocumentFileLocation()
        location.id = fileId
        location.accessHash = accessHash
        location.fileReference = fileReference
        location.thumbSize = ""
        
        // 分块下载
        var allData = ArrayList<Byte>()
        var offset: Int64 = 0
        var done = false
        
        while (!done) {
            let req = UploadGetFile()
            req.precise = true
            req.location = location
            req.offset = offset
            req.limit = CHUNK_SIZE
            
            let responseData = client.sendRequest(req.toBytes())
            
            if (responseData.size < 8) {
                Hilog.info(0, "CjTelegram", "[FileDownload] Empty chunk at offset ${offset}")
                break
            }
            
            // 解析 upload.file 响应
            let d = TLDeserializer(responseData)
            let constructor = d.readUInt32()
            
            if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
                let errorCode = d.readInt32()
                let errorMessage = d.readString()
                Hilog.info(0, "CjTelegram", "[FileDownload] RPC Error: ${errorCode} - ${errorMessage}")
                break
            }
            
            // upload.file#96a18d5 type:storage.FileType mtime:int bytes:bytes
            if (constructor == 0x096a18d5) {
                let _ = d.readUInt32()  // type constructor
                let _ = d.readInt32()    // mtime
                let chunkBytes = d.readBytes()
                
                for (b in chunkBytes) {
                    allData.add(b)
                }
                
                Hilog.info(0, "CjTelegram", "[FileDownload] Chunk: offset=${offset}, size=${chunkBytes.size}")
                
                if (chunkBytes.size < Int64(CHUNK_SIZE)) {
                    done = true  // 最后一块
                } else {
                    offset += Int64(CHUNK_SIZE)
                }
            } else {
                Hilog.info(0, "CjTelegram", "[FileDownload] Unknown response: ${constructor}")
                break
            }
        }
        
        // 转换为 Array<Byte>
        let result = Array<Byte>(allData.size, repeat: 0)
        for (i in 0..allData.size) {
            result[i] = allData[i]
        }
        
        // 缓存
        if (result.size > 0) {
            this.downloadCache[fileId] = result
        }
        
        Hilog.info(0, "CjTelegram", "[FileDownload] Downloaded ${result.size} bytes")
        return result
    }
    
    private func photoCacheKey(photoId: Int64, thumbSize: String): Int64 {
        let sizeOffset: Int64 = if (thumbSize == "s" || thumbSize == "m") { 1 }
            else if (thumbSize == "y") { 3 }
            else { 2 }
        return photoId ^ sizeOffset
    }

    /**
     * 下载照片（Phase P5-14: 多尺寸支持）
     * 
     * thumbSize 参数决定下载的照片分辨率:
     *   's' - 小缩略图 (~100x100)
     *   'm' - 中等 (~320x320)，适用于聊天气泡
     *   'x' - 大图 (~800x800)，默认尺寸
     *   'y' - 超大图 (~1280x1280)，适用于全屏查看
     */
    public func downloadPhoto(
        photoId: Int64,
        accessHash: Int64,
        fileReference: Array<Byte>,
        thumbSize!: String = "x"
    ): Array<Byte> {
        let cacheKey = this.photoCacheKey(photoId, thumbSize)
        Hilog.info(0, "CjTelegram", "[FileDownload] downloadPhoto: photoId=${photoId}, thumb=${thumbSize}")
        
        if (this.downloadCache.contains(cacheKey)) {
            return this.downloadCache[cacheKey]
        }
        
        let client = getMTProtoClient()
        
        let location = InputPhotoFileLocation()
        location.id = photoId
        location.accessHash = accessHash
        location.fileReference = fileReference
        location.thumbSize = thumbSize
        
        let req = UploadGetFile()
        req.precise = true
        req.location = location
        req.offset = 0
        req.limit = if (thumbSize == "y") { 2097152 } else { 1048576 }  // 2MB for y, 1MB for others
        
        let responseData = client.sendRequest(req.toBytes())
        
        if (responseData.size < 8) {
            return Array<Byte>(0, repeat: 0)
        }
        
        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()
        
        if (constructor == 0x096a18d5) {
            let _ = d.readUInt32()  // type
            let _ = d.readInt32()   // mtime
            let photoBytes = d.readBytes()
            
            let result = Array<Byte>(photoBytes.size, repeat: 0)
            for (i in 0..photoBytes.size) {
                result[i] = photoBytes[i]
            }
            
            this.downloadCache[cacheKey] = result
            return result
        }
        
        return Array<Byte>(0, repeat: 0)
    }
    
    /**
     * 下载文档缩略图（视频预览等）
     * 
     * 使用 InputDocumentFileLocation + thumbSize 来获取文档的缩略图，
     * 而不是下载完整文件。缩略图通常很小（< 100KB），适用于聊天预览。
     */
    public func downloadDocumentThumb(
        fileId: Int64,
        accessHash: Int64,
        fileReference: Array<Byte>,
        thumbSize!: String = "m"  // m = medium, x = large
    ): Array<Byte> {
        let cacheKey = fileId ^ Int64(thumbSize.size)
        Hilog.info(0, "CjTelegram", "[FileDownload] downloadDocumentThumb: fileId=${fileId}, thumb=${thumbSize}")
        
        if (this.downloadCache.contains(cacheKey)) {
            return this.downloadCache[cacheKey]
        }
        
        let client = getMTProtoClient()
        
        let location = InputDocumentFileLocation()
        location.id = fileId
        location.accessHash = accessHash
        location.fileReference = fileReference
        location.thumbSize = thumbSize
        
        let req = UploadGetFile()
        req.precise = true
        req.location = location
        req.offset = 0
        req.limit = 1048576  // 1MB for thumbnails
        
        let responseData = client.sendRequest(req.toBytes())
        
        if (responseData.size < 8) {
            Hilog.info(0, "CjTelegram", "[FileDownload] Empty thumb response for fileId=${fileId}")
            return Array<Byte>(0, repeat: 0)
        }
        
        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()
        
        if (constructor == 0x096a18d5) {
            let _ = d.readUInt32()  // type
            let _ = d.readInt32()   // mtime
            let thumbBytes = d.readBytes()
            
            let result = Array<Byte>(thumbBytes.size, repeat: 0)
            for (i in 0..thumbBytes.size) {
                result[i] = thumbBytes[i]
            }
            
            this.downloadCache[cacheKey] = result
            Hilog.info(0, "CjTelegram", "[FileDownload] Downloaded thumb: ${result.size} bytes")
            return result
        }
        
        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[FileDownload] Thumb RPC Error: ${errorCode} - ${errorMessage}")
        }
        
        return Array<Byte>(0, repeat: 0)
    }

    /**
     * 下载用户/群组头像（全量，非 strippedThumb）
     * 
     * 使用 InputPeerPhotoFileLocation，不需要 file_reference。
     * 支持跨 DC 下载（头像可能存储在不同 DC）。
     *
     * @param userId 用户 ID
     * @param accessHash 用户 access_hash
     * @param photoId 头像 photo_id
     * @param dcId 头像所在 DC
     * @param big true=大头像(~800x800), false=小头像(~160x160)
     */
    public func downloadUserPhoto(
        userId: Int64,
        accessHash: Int64,
        photoId: Int64,
        dcId: Int32,
        big!: Bool = false
    ): Array<Byte> {
        let cacheKey = photoId ^ (if (big) { Int64(1) } else { Int64(0) })
        Hilog.info(0, "CjTelegram", "[FileDownload] downloadUserPhoto: userId=${userId}, photoId=${photoId}, dc=${dcId}, big=${big}")

        if (this.downloadCache.contains(cacheKey)) {
            Hilog.info(0, "CjTelegram", "[FileDownload] Avatar cache hit for userId=${userId}")
            return this.downloadCache[cacheKey]
        }

        let peer = InputPeerUser()
        peer.userId = userId
        peer.accessHash = accessHash

        let location = InputPeerPhotoFileLocation()
        location.big = big
        location.peer = peer
        location.photoId = photoId

        let client = getClientForDC(Int64(dcId))

        let req = UploadGetFile()
        req.precise = true
        req.location = location
        req.offset = 0
        req.limit = if (big) { 2097152 } else { 1048576 }

        let responseData = client.sendRequest(req.toBytes())

        if (responseData.size < 8) {
            Hilog.info(0, "CjTelegram", "[FileDownload] Empty avatar response for userId=${userId}")
            return Array<Byte>(0, repeat: 0)
        }

        let d = TLDeserializer(responseData)
        let constructor = d.readUInt32()

        if (constructor == 0x096a18d5) {
            let _ = d.readUInt32()  // type
            let _ = d.readInt32()   // mtime
            let photoBytes = d.readBytes()

            let result = Array<Byte>(photoBytes.size, repeat: 0)
            for (i in 0..photoBytes.size) {
                result[i] = photoBytes[i]
            }

            if (result.size > 0) {
                this.downloadCache[cacheKey] = result
                Hilog.info(0, "CjTelegram", "[FileDownload] Avatar downloaded: ${result.size} bytes for userId=${userId}")
            }
            return result
        }

        if (constructor == TLConstructors.RPC_ERROR || constructor == 0x2144ca19) {
            let errorCode = d.readInt32()
            let errorMessage = d.readString()
            Hilog.info(0, "CjTelegram", "[FileDownload] Avatar RPC Error: ${errorCode} - ${errorMessage}")
        } else {
            Hilog.info(0, "CjTelegram", "[FileDownload] Avatar unknown response: 0x${constructor}")
        }

        return Array<Byte>(0, repeat: 0)
    }

    /**
     * 清除下载缓存
     */
    public func clearCache() {
        this.downloadCache = HashMap<Int64, Array<Byte>>()
    }
}
