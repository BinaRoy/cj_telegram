package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.*
import ohos_app_cangjie_entry.core.mtproto.*
import ohos_app_cangjie_entry.core.storage.getAuthStorage
import std.collection.ArrayList
import std.sync.*
import std.time.*
import kit.CoreFileKit.*
import ohos_app_cangjie_entry.components.*

/**
 * 编辑个人资料页面（Phase F3）
 * 
 * 参照 TelegramHarmony EditProfilePage.ets
 * 
 * 功能:
 * - 编辑头像
 * - 编辑名字、姓氏
 * - 编辑用户名
 * - 编辑 Bio
 * - 查看手机号（只读）
 */
@Component
public class EditProfilePage {
    @Consume var pageStack: NavPathStack
    
    @State var firstName: String = ""
    @State var lastName: String = ""
    @State var username: String = ""
    @State var bio: String = ""
    @State var phone: String = ""
    @State var avatarText: String = "U"
    @State var avatarLocalPath: String = ""
    @State var isUploadingPhoto: Bool = false
    @State var showPhotoOptions: Bool = false
    @State var showPhotoPicker: Bool = false
    @State var isSaving: Bool = false
    @State var hasChanges: Bool = false
    
    var originalFirstName: String = ""
    var originalLastName: String = ""
    var originalUsername: String = ""
    var originalBio: String = ""
    
    protected override func aboutToAppear(): Unit {
        let authService = getRealAuthService()
        match (authService.getCurrentUser()) {
            case Some(user) =>
                this.firstName = user.firstName
                this.lastName = user.lastName
                this.username = user.username
                this.phone = user.phone
                this.avatarText = if (user.firstName.size > 0) { user.firstName.toRuneArray()[0].toString() } else { "U" }
                
                this.originalFirstName = user.firstName
                this.originalLastName = user.lastName
                this.originalUsername = user.username
                // Phase L5: 加载当前用户头像
                let photoPath = getUserPhotoService().getUserPhotoPath(user.id)
                if (photoPath.size > 0) {
                    this.avatarLocalPath = photoPath
                }
            case None =>
                Hilog.info(0, "CjTelegram", "[EditProfilePage] No current user")
        }
    }
    
    func checkChanges() {
        this.hasChanges = (this.firstName != this.originalFirstName) ||
            (this.lastName != this.originalLastName) ||
            (this.username != this.originalUsername) ||
            (this.bio != this.originalBio)
    }
    
    public func build() {
        NavDestination() {
        Stack {
        Column {
            // 导航栏
            Row {
                Text("取消")
                    .fontSize(17)
                    .fontColor(0x317AFF)
                    .onClick({ evt =>
                        this.pageStack.pop()
                    })
                
                Text("编辑资料")
                    .fontSize(17)
                    .fontWeight(FontWeight.Medium)
                    .layoutWeight(1)
                    .textAlign(TextAlign.Center)
                
                if (this.isSaving) {
                    LoadingProgress()
                        .width(24)
                        .height(24)
                        .color(0x317AFF)
                } else {
                    Text("完成")
                        .fontSize(17)
                        .fontColor(if (this.hasChanges) { 0x317AFF } else { 0xC7C7CC })
                        .fontWeight(FontWeight.Medium)
                        .onClick({ evt =>
                            if (this.hasChanges && !this.isSaving) {
                                this.isSaving = true
                                let fNameCopy = this.firstName
                                let lNameCopy = this.lastName
                                let bioCopy = this.bio
                                Hilog.info(0, "CjTelegram", "[EditProfilePage] Saving profile...")

                                spawn {
                                    try {
                                        let client = getMTProtoClient()
                                        let req = AccountUpdateProfile()
                                        req.firstName = Some(fNameCopy)
                                        req.lastName = Some(lNameCopy)
                                        req.about = Some(bioCopy)
                                        let responseData = client.sendRequest(req.toBytes())

                                        if (responseData.size >= 4) {
                                            let checkD = TLDeserializer(responseData)
                                            let ctor = checkD.readUInt32()
                                            if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                                                let errCode = checkD.readInt32()
                                                let errMsg = checkD.readString()
                                                Hilog.info(0, "CjTelegram", "[EditProfilePage] RPC Error: ${errCode} - ${errMsg}")
                                                launch { this.isSaving = false }
                                                return
                                            }
                                        }

                                        Hilog.info(0, "CjTelegram", "[EditProfilePage] Profile updated successfully")
                                        let authStorage = getAuthStorage()
                                        match (authStorage.getUserData()) {
                                            case Some(userData) =>
                                                userData.firstName = fNameCopy
                                                userData.lastName = lNameCopy
                                                authStorage.saveUserData(userData)
                                            case None => ()
                                        }
                                        launch {
                                            this.isSaving = false
                                            this.hasChanges = false
                                            this.pageStack.pop()
                                        }
                                    } catch (e: Exception) {
                                        Hilog.info(0, "CjTelegram", "[EditProfilePage] Save failed: ${e}")
                                        launch { this.isSaving = false }
                                    }
                                }
                            }
                        })
                }
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .backgroundColor(0xFFFFFF)
            .alignItems(VerticalAlign.Center)
            
            // 滚动内容
            Scroll {
                Column {
                    // 头像区域 (Phase L5: 支持真实头像 + 上传)
                    Column {
                        // 头像（有照片时显示照片，无照片时显示文字）
                        if (this.avatarLocalPath.size > 0) {
                            Image(this.avatarLocalPath)
                                .width(100)
                                .height(100)
                                .borderRadius(50)
                                .objectFit(ImageFit.Cover)
                        } else {
                            Text(this.avatarText)
                                .fontSize(36)
                                .fontColor(0xFFFFFF)
                                .width(100)
                                .height(100)
                                .borderRadius(50)
                                .backgroundColor(0x317AFF)
                                .textAlign(TextAlign.Center)
                        }
                        
                        if (this.isUploadingPhoto) {
                            Row {
                                LoadingProgress()
                                    .width(16)
                                    .height(16)
                                    .color(0x317AFF)
                                Text("上传中...")
                                    .fontSize(15)
                                    .fontColor(0x317AFF)
                                    .margin(left: 8)
                            }
                            .margin(top: 12)
                        } else {
                            Text("更换头像")
                                .fontSize(15)
                                .fontColor(0x317AFF)
                                .margin(top: 12)
                                .onClick({ evt =>
                                    Hilog.info(0, "CjTelegram", "[EditProfilePage] Change avatar tapped")
                                    this.showPhotoOptions = true
                                })
                        }
                    }
                    .width(100.percent)
                    .padding(top: 24, bottom: 24)
                    .backgroundColor(0xFFFFFF)
                    .alignItems(HorizontalAlign.Center)
                    .onClick({ evt =>
                        if (!this.isUploadingPhoto) {
                            this.showPhotoOptions = !this.showPhotoOptions
                        }
                    })
                    
                    // 头像操作面板 (Phase P3-3)
                    if (this.showPhotoOptions) {
                        Column {
                            Row {
                                Text("Choose from Gallery")
                                    .fontSize(16)
                                    .fontColor(0x317AFF)
                                    .onClick({ evt =>
                                        this.showPhotoOptions = false
                                        this.showPhotoPicker = true
                                    })
                            }
                            .width(100.percent)
                            .height(48)
                            .justifyContent(FlexAlign.Center)
                            
                            if (this.avatarLocalPath.size > 0) {
                                Divider().color(0xE5E5EA).strokeWidth(1)
                                Row {
                                    Text("Delete Photo")
                                        .fontSize(16)
                                        .fontColor(0xFF3B30)
                                        .onClick({ evt =>
                                            this.showPhotoOptions = false
                                            this.deleteProfilePhoto()
                                        })
                                }
                                .width(100.percent)
                                .height(48)
                                .justifyContent(FlexAlign.Center)
                            }
                            
                            Divider().color(0xE5E5EA).strokeWidth(1)
                            Row {
                                Text("Cancel")
                                    .fontSize(16)
                                    .fontColor(0x000000)
                                    .onClick({ evt =>
                                        this.showPhotoOptions = false
                                    })
                            }
                            .width(100.percent)
                            .height(48)
                            .justifyContent(FlexAlign.Center)
                        }
                        .width(100.percent)
                        .backgroundColor(0xFFFFFF)
                        .borderRadius(10)
                        .margin(left: 16, right: 16, top: 8)
                    }

                    // 基本信息
                    Text("姓名")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        // 名字
                        Row {
                            Text("名字")
                                .fontSize(17)
                                .fontColor(0x8E8E93)
                                .width(80)
                            
                            TextInput(text: this.firstName, placeholder: "必填")
                                .layoutWeight(1)
                                .height(44)
                                .backgroundColor(0x00000000)
                                .fontSize(17)
                                .fontColor(0x000000)
                                .onChange({ value: String =>
                                    this.firstName = value
                                    this.checkChanges()
                                })
                        }
                        .width(100.percent)
                        .padding(left: 16, right: 16)
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 96)
                        
                        // 姓氏
                        Row {
                            Text("姓氏")
                                .fontSize(17)
                                .fontColor(0x8E8E93)
                                .width(80)
                            
                            TextInput(text: this.lastName, placeholder: "可选")
                                .layoutWeight(1)
                                .height(44)
                                .backgroundColor(0x00000000)
                                .fontSize(17)
                                .fontColor(0x000000)
                                .onChange({ value: String =>
                                    this.lastName = value
                                    this.checkChanges()
                                })
                        }
                        .width(100.percent)
                        .padding(left: 16, right: 16)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16)
                    
                    // 用户名
                    Text("用户名")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Row {
                            Text("@")
                                .fontSize(17)
                                .fontColor(0x8E8E93)
                            
                            TextInput(text: this.username, placeholder: "设置用户名")
                                .layoutWeight(1)
                                .height(48)
                                .backgroundColor(0x00000000)
                                .fontSize(17)
                                .fontColor(0x000000)
                                .onChange({ value: String =>
                                    this.username = value
                                    this.checkChanges()
                                })
                        }
                        .width(100.percent)
                        .padding(left: 16, right: 16)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16)
                    
                    Text("你可以在 Telegram 上设置用户名。设置后，别人可以通过用户名找到你。")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, right: 16, top: 8)
                        .width(100.percent)
                    
                    // Bio
                    Text("简介")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        TextArea(text: this.bio, placeholder: "添加几句关于你自己的话")
                            .width(100.percent)
                            .height(100)
                            .backgroundColor(0x00000000)
                            .fontSize(17)
                            .fontColor(0x000000)
                            .padding(left: 16, right: 16, top: 12, bottom: 12)
                            .onChange({ value: String =>
                                if (value.size <= 70) {
                                    this.bio = value
                                    this.checkChanges()
                                }
                            })
                        
                        Row {
                            Blank().layoutWeight(1)
                            Text("${this.bio.size}/70")
                                .fontSize(13)
                                .fontColor(0x8E8E93)
                        }
                        .width(100.percent)
                        .padding(left: 16, right: 16, bottom: 8)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16)
                    
                    Text("添加诸如年龄、职业或城市等信息。例如：23岁，来自北京的设计师。")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, right: 16, top: 8)
                        .width(100.percent)
                    
                    // 手机号（只读）
                    Text("手机号")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Row {
                            Text(if (this.phone.size > 0) { "+${this.phone}" } else { "+86 XXX XXXX XXXX" })
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            
                            Text("更改")
                                .fontSize(17)
                                .fontColor(0x317AFF)
                            
                            Text("›")
                                .fontSize(20)
                                .fontColor(0xC7C7CC)
                                .margin(left: 8)
                        }
                        .width(100.percent)
                        .height(48)
                        .padding(left: 16, right: 16)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(10)
                    .margin(left: 16, right: 16, bottom: 32)
                }
                .width(100.percent)
            }
            .layoutWeight(1)
            .backgroundColor(0xF2F2F7)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xF2F2F7)

        // PhotoPicker overlay (Phase P3-3)
        if (this.showPhotoPicker) {
            Column {}
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0x33000000)
                .onClick({ evt =>
                    this.showPhotoPicker = false
                })

            Column {
                PhotoPicker(
                    maxSelect: 1,
                    onSelect: { photos: ArrayList<SelectedPhoto> =>
                        this.showPhotoPicker = false
                        if (!photos.isEmpty()) {
                            this.uploadSelectedPhoto(photos[0])
                        }
                    },
                    onClose: { =>
                        this.showPhotoPicker = false
                    }
                )
            }
            .width(100.percent)
            .position(x: 0, y: 40.percent)
        }
        }
        .width(100.percent)
        .height(100.percent)
        }
        .hideTitleBar(true)
    }

    /**
     * 上传选中的头像到 MTProto (Phase P3-3)
     * 流程：读取文件字节 → FileUploadService 分片上传 → photos.uploadProfilePhoto
     */
    func uploadSelectedPhoto(photo: SelectedPhoto) {
        this.isUploadingPhoto = true
        Hilog.info(0, "CjTelegram", "[EditProfilePage] Starting profile photo upload...")

        let uriCopy = photo.uri
        let fileNameCopy = photo.fileName

        spawn {
            try {
                var realPath = uriCopy
                if (realPath.startsWith("file://")) {
                    realPath = realPath[7..]
                }

                // Read file bytes inline (readFileBytes not accessible from @Component macro context)
                let file = FileIo.open(realPath, mode: 0o0)
                let stat = FileIo.stat(realPath)
                let fileSize = stat.size
                if (fileSize <= 0) {
                    FileIo.close(file)
                    Hilog.info(0, "CjTelegram", "[EditProfilePage] Photo file is empty")
                    launch { this.isUploadingPhoto = false }
                    return
                }
                if (fileSize > 10485760) {
                    FileIo.close(file)
                    Hilog.info(0, "CjTelegram", "[EditProfilePage] Photo too large (> 10MB)")
                    launch { this.isUploadingPhoto = false }
                    return
                }
                let photoData = Array<Byte>(fileSize, repeat: 0)
                let _ = FileIo.read(file.fd, photoData)
                FileIo.close(file)

                Hilog.info(0, "CjTelegram", "[EditProfilePage] Photo data read OK")

                let uploadSvc = getFileUploadService()
                let inputFileOpt = uploadSvc.uploadFile(photoData, fileNameCopy)

                match (inputFileOpt) {
                    case Some(inputFile) =>
                        Hilog.info(0, "CjTelegram", "[EditProfilePage] File uploaded, calling photos.uploadProfilePhoto...")

                        let req = PhotosUploadProfilePhoto()
                        req.file = inputFile
                        let client = getMTProtoClient()
                        let responseData = client.sendRequest(req.toBytes())

                        if (responseData.size >= 4) {
                            let deser = TLDeserializer(responseData)
                            let ctor = deser.readUInt32()
                            if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                                let errCode = deser.readInt32()
                                let errMsg = deser.readString()
                                Hilog.info(0, "CjTelegram", "[EditProfilePage] Upload RPC Error: ${errCode} - ${errMsg}")
                                launch { this.isUploadingPhoto = false }
                                return
                            }
                        }

                        Hilog.info(0, "CjTelegram", "[EditProfilePage] Profile photo uploaded successfully")

                        // Save a local copy as avatar cache
                        let userId = getCurrentUserId()
                        if (userId > 0) {
                            let filesDir = getAppFilesDir()
                            if (filesDir.size > 0) {
                                let avatarDir = filesDir + "/avatars"
                                try { FileIo.mkdir(avatarDir) } catch (_e: Exception) {}
                                let avatarPath = avatarDir + "/avatar_${userId}.jpg"
                                try {
                                    let file = FileIo.open(avatarPath, mode: 0o1101)
                                    FileIo.write(file.fd, photoData)
                                    FileIo.close(file)
                                    let uri = "file://" + avatarPath
                                    getUserPhotoService().setUserPhotoPath(userId, uri)
                                    Hilog.info(0, "CjTelegram", "[EditProfilePage] Avatar cached locally")
                                } catch (e: Exception) {
                                    Hilog.info(0, "CjTelegram", "[EditProfilePage] Cache save error: ${e}")
                                }
                            }
                        }

                        // Also show the selected photo immediately
                        launch {
                            this.avatarLocalPath = uriCopy
                            this.isUploadingPhoto = false
                        }

                    case None =>
                        Hilog.info(0, "CjTelegram", "[EditProfilePage] File upload failed")
                        launch { this.isUploadingPhoto = false }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[EditProfilePage] Upload failed: ${e}")
                launch { this.isUploadingPhoto = false }
            }
        }
    }

    /**
     * 删除当前头像 (Phase P3-3)
     * 调用 photos.deletePhotos API
     */
    func deleteProfilePhoto() {
        this.isUploadingPhoto = true
        Hilog.info(0, "CjTelegram", "[EditProfilePage] Deleting profile photo...")

        spawn {
            try {
                // We send a photos.deletePhotos with an empty InputPhoto vector
                // to remove the current profile photo.
                // In practice, we'd need the current photo id/access_hash, but
                // a simpler approach is to upload an empty photo or use
                // photos.updateProfilePhoto with no file.
                // For now, send deletePhotos with id=0 (current photo)
                let client = getMTProtoClient()
                let req = PhotosDeletePhotos()
                req.photoIds.add(0)
                req.accessHashes.add(0)
                req.fileReferences.add(Array<Byte>(0, repeat: 0))
                let responseData = client.sendRequest(req.toBytes())

                if (responseData.size >= 4) {
                    let deser = TLDeserializer(responseData)
                    let ctor = deser.readUInt32()
                    if (ctor == TLConstructors.RPC_ERROR || ctor == 0x2144ca19) {
                        let errCode = deser.readInt32()
                        let errMsg = deser.readString()
                        Hilog.info(0, "CjTelegram", "[EditProfilePage] Delete RPC Error: ${errCode} - ${errMsg}")
                        launch { this.isUploadingPhoto = false }
                        return
                    }
                }

                Hilog.info(0, "CjTelegram", "[EditProfilePage] Profile photo deleted")

                // Clear local cache
                let userId = getCurrentUserId()
                if (userId > 0) {
                    getUserPhotoService().clearUserPhoto(userId)
                }
                launch {
                    this.avatarLocalPath = ""
                    this.isUploadingPhoto = false
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[EditProfilePage] Delete photo error: ${e}")
                launch { this.isUploadingPhoto = false }
            }
        }
    }
}
