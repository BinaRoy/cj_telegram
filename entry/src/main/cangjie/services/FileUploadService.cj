package ohos_app_cangjie_entry.services

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.mtproto.*
import std.collection.ArrayList
import std.random.Random

/**
 * 文件上传服务（Phase D）
 * 
 * 对应 TelegramHarmony FileUploadService.ets (289 行)
 * 
 * 功能:
 * - 分块上传文件
 * - 支持小文件 (<10MB) 和大文件 (>=10MB)
 * - 返回 InputFile 用于 sendMedia
 */
private var _fileUploadInstance: Option<FileUploadService> = None

public func getFileUploadService(): FileUploadService {
    match (_fileUploadInstance) {
        case Some(inst) => return inst
        case None =>
            let inst = FileUploadService()
            _fileUploadInstance = Some(inst)
            return inst
    }
}

public class FileUploadService {
    private static let CHUNK_SIZE: Int32 = 524288  // 512KB
    private static let BIG_FILE_THRESHOLD: Int64 = 10485760  // 10MB
    private static let _rand = Random()
    
    /**
     * 上传文件
     * 
     * @param data 文件数据
     * @param fileName 文件名
     * @return InputFile TL 对象，用于 sendMedia
     */
    public func uploadFile(data: Array<Byte>, fileName: String): Option<TLObject> {
        Hilog.info(0, "CjTelegram", "[FileUpload] uploadFile: name=${fileName}, size=${data.size}")
        
        let client = getMTProtoClient()
        let fileId = generateFileId()
        let totalSize = Int64(data.size)
        let chunkSize = Int64(CHUNK_SIZE)
        let totalParts = Int32((totalSize + chunkSize - 1) / chunkSize)
        let isBigFile = totalSize >= BIG_FILE_THRESHOLD
        
        Hilog.info(0, "CjTelegram", "[FileUpload] fileId=${fileId}, parts=${totalParts}, big=${isBigFile}")
        
        var partIndex: Int32 = 0
        var offset: Int64 = 0
        
        while (offset < totalSize) {
            let end = if (offset + chunkSize > totalSize) { totalSize } else { offset + chunkSize }
            let chunkLength = end - offset
            
            // 提取数据块
            let chunk = Array<Byte>(chunkLength, repeat: 0)
            for (i in 0..chunkLength) {
                chunk[i] = data[offset + i]
            }
            
            if (isBigFile) {
                let req = UploadSaveBigFilePart()
                req.fileId = fileId
                req.filePart = partIndex
                req.fileTotalParts = totalParts
                req.bytes = chunk
                
                let response = client.sendRequest(req.toBytes())
                if (response.size == 0) {
                    Hilog.info(0, "CjTelegram", "[FileUpload] Upload failed at part ${partIndex}")
                    return None
                }
            } else {
                let req = UploadSaveFilePart()
                req.fileId = fileId
                req.filePart = partIndex
                req.bytes = chunk
                
                let response = client.sendRequest(req.toBytes())
                if (response.size == 0) {
                    Hilog.info(0, "CjTelegram", "[FileUpload] Upload failed at part ${partIndex}")
                    return None
                }
            }
            
            Hilog.info(0, "CjTelegram", "[FileUpload] Part ${partIndex}/${totalParts} uploaded")
            partIndex += 1
            offset = end
        }
        
        // 返回 InputFile 对象
        if (isBigFile) {
            let inputFile = InputFileBig()
            inputFile.id = fileId
            inputFile.parts = totalParts
            inputFile.name = fileName
            return Some(inputFile)
        } else {
            let inputFile = InputFileUploaded()
            inputFile.id = fileId
            inputFile.parts = totalParts
            inputFile.name = fileName
            inputFile.md5Checksum = ""  // 可选
            return Some(inputFile)
        }
    }
    
    private func generateFileId(): Int64 {
        let high = Int64(_rand.nextUInt32() & 0x7FFFFFFF)
        let low = Int64(_rand.nextUInt32())
        return (high << 32) | (low & 0xFFFFFFFF)
    }
}
