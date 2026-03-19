package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import std.sync.*
import ohos_app_cangjie_entry.services.{
    getNotificationSoundSelectionService,
    getAppFilesDir
}
import ohos_app_cangjie_entry.services.RingtoneEntry
import ohos_app_cangjie_entry.components.FileBrowser
import kit.CoreFileKit.*

/**
 * 通知铃声选择页面（Phase NSND）
 *
 * 对应 iOS NotificationSoundSelectionUI
 * 分区显示: 云端铃声、现代铃声、经典铃声
 * 支持: 选择铃声、上传自定义铃声、删除云端铃声
 *
 * 音频播放预览: deferred（鸿蒙 AVPlayer API 兼容性待验证）
 */
@Component
public class NotificationSoundSelectionPage {
    @Consume var pageStack: NavPathStack

    @State var cloudRingtones: ArrayList<RingtoneEntry> = ArrayList<RingtoneEntry>()
    @State var selectedId: Int64 = 0
    @State var selectedAccessHash: Int64 = 0
    @State var selectedFileRef: Array<Byte> = Array<Byte>(0, repeat: 0)
    @State var isLoading: Bool = true
    @State var showFileBrowser: Bool = false
    @State var isUploading: Bool = false
    @State var statusMessage: String = ""

    public func aboutToAppear(): Unit {
        this.loadRingtones()
    }

    private func loadRingtones(): Unit {
        let _ = spawn {
            let service = getNotificationSoundSelectionService()
            let (list, _hash) = service.getSavedRingtones(0)
            launch {
                this.cloudRingtones = list
                this.isLoading = false
                if (list.isEmpty() && this.selectedId == 0) {
                    this.selectedId = -1
                }
            }
        }
    }

    private func onSelectDefault(): Unit {
        this.selectedId = 0
        this.selectedAccessHash = 0
        this.selectedFileRef = Array<Byte>(0, repeat: 0)
        this.saveSelectionAndPop()
    }

    private func onSelectNone(): Unit {
        this.selectedId = -1
        this.selectedAccessHash = 0
        this.selectedFileRef = Array<Byte>(0, repeat: 0)
        this.saveSelectionAndPop()
    }

    private func onSelectSound(entry: RingtoneEntry): Unit {
        this.selectedId = entry.id
        this.selectedAccessHash = entry.accessHash
        this.selectedFileRef = entry.fileReference
        this.saveSelectionAndPop()
    }

    private func saveSelectionAndPop(): Unit {
        let service = getNotificationSoundSelectionService()
        service.setSelectedSound(this.selectedId, this.selectedAccessHash, this.selectedFileRef)
        this.pageStack.pop()
    }

    private func onCancel(): Unit {
        this.pageStack.pop()
    }

    private func onUploadClick(): Unit {
        this.showFileBrowser = true
    }

    private func onFileSelected(path: String, fileName: String, mimeType: String): Unit {
        this.showFileBrowser = false
        if (!fileName.toAsciiLower().endsWith(".mp3") && !fileName.toAsciiLower().endsWith(".ogg")) {
            this.statusMessage = "Please select MP3 or OGG file"
            return
        }
        this.isUploading = true
        this.statusMessage = ""
        let _ = spawn {
            var success = false
            try {
                let data = this.readFileBytes(path)
                if (data.size > 0) {
                    let service = getNotificationSoundSelectionService()
                    let (docId, accessHash, fileRef) = service.uploadRingtone(data, fileName)
                    if (docId != 0) {
                        let saved = service.saveRingtone(docId, accessHash, fileRef)
                        if (saved) {
                            success = true
                        }
                    }
                }
            } catch (e: Exception) {
                Hilog.info(0, "CjTelegram", "[NSND] Upload error: ${e}")
            }
            let ok = success
            launch {
                this.isUploading = false
                if (ok) {
                    this.statusMessage = "Uploaded successfully"
                    this.loadRingtones()
                } else {
                    this.statusMessage = "Upload failed"
                }
            }
        }
    }

    private func readFileBytes(path: String): Array<Byte> {
        let result = Array<Byte>(0, repeat: 0)
        try {
            let file = FileIo.open(path, mode: 0o0)
            let stat = FileIo.stat(path)
            let data = Array<Byte>(stat.size, repeat: 0)
            let n = FileIo.read(file.fd, data)
            FileIo.close(file)
            if (n > 0) {
                return Array<Byte>(n, { i: Int64 => data[i] })
            }
        } catch (_e: Exception) {}
        return result
    }

    private func onDeleteSound(entry: RingtoneEntry): Unit {
        let _ = spawn {
            let service = getNotificationSoundSelectionService()
            let ok = service.deleteRingtone(entry.id, entry.accessHash, entry.fileReference)
            launch {
                if (ok) {
                    if (this.selectedId == entry.id) {
                        this.selectedId = -1
                        this.selectedAccessHash = 0
                        this.selectedFileRef = Array<Byte>(0, repeat: 0)
                    }
                    this.loadRingtones()
                }
            }
        }
    }

    public func build() {
        NavDestination() {
        Column {
            Row {
                Text("Cancel")
                    .fontSize(16)
                    .fontColor(0x317AFF)
                    .onClick({ _ => this.onCancel() })
                Blank().layoutWeight(1)
                Text("Text Tone")
                    .fontSize(18)
                    .fontWeight(FontWeight.Bold)
                Blank().layoutWeight(1)
                Text("Done")
                    .fontSize(16)
                    .fontColor(0x317AFF)
                    .fontWeight(FontWeight.Medium)
                    .onClick({ _ => this.saveSelectionAndPop() })
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .backgroundColor(0xFFFFFF)
            .alignItems(VerticalAlign.Center)

            if (this.isLoading) {
                Column {
                    LoadingProgress().width(32).height(32)
                    Text("Loading...")
                        .fontSize(14)
                        .fontColor(0x8E8E93)
                        .margin(top: 8)
                }
                .width(100.percent)
                .layoutWeight(1)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
            } else {
            Scroll {
                Column {
                    Text("CLOUD TONES")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 16, bottom: 8)
                        .width(100.percent)

                    ForEach(this.cloudRingtones.toArray(), { entry: RingtoneEntry, idx: Int64 =>
                        Row {
                            Column {
                                Row {
                                    Text(if (entry.title.size > 0) { entry.title } else { "Sound ${entry.id}" })
                                        .fontSize(17)
                                        .fontColor(0x000000)
                                        .layoutWeight(1)
                                    if (this.selectedId == entry.id) {
                                        Text("✓")
                                            .fontSize(16)
                                            .fontColor(0x317AFF)
                                    }
                                }
                                .width(100.percent)
                            }
                            .layoutWeight(1)
                            .onClick({ _ => this.onSelectSound(entry) })
                            Text("Delete")
                                .fontSize(14)
                                .fontColor(0xFF3B30)
                                .margin(left: 8)
                                .onClick({ _ => this.onDeleteSound(entry) })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .alignItems(VerticalAlign.Center)
                    })

                    Row {
                        Text("Upload Sound")
                            .fontSize(17)
                            .fontColor(0x317AFF)
                            .layoutWeight(1)
                        Text("↑")
                            .fontSize(18)
                            .fontColor(0x317AFF)
                    }
                    .width(100.percent)
                    .height(56)
                    .padding(left: 16, right: 16)
                    .onClick({ _ => this.onUploadClick() })

                    Text("ALERT TONES")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)

                    Row {
                        Text("Default")
                            .fontSize(17)
                            .fontColor(0x000000)
                            .layoutWeight(1)
                        if (this.selectedId == 0) {
                            Text("✓")
                                .fontSize(16)
                                .fontColor(0x317AFF)
                        }
                    }
                    .width(100.percent)
                    .height(56)
                    .padding(left: 16, right: 16)
                    .onClick({ _ => this.onSelectDefault() })

                    Row {
                        Text("None")
                            .fontSize(17)
                            .fontColor(0x000000)
                            .layoutWeight(1)
                        if (this.selectedId == -1) {
                            Text("✓")
                                .fontSize(16)
                                .fontColor(0x317AFF)
                        }
                    }
                    .width(100.percent)
                    .height(56)
                    .padding(left: 16, right: 16)
                    .onClick({ _ => this.onSelectNone() })

                    Text("CLASSIC TONES")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)

                    Text("Built-in classic tones (deferred)")
                        .fontSize(15)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, bottom: 32)
                        .width(100.percent)

                    if (this.statusMessage.size > 0) {
                        Text(this.statusMessage)
                            .fontSize(14)
                            .fontColor(0xFF3B30)
                            .margin(left: 16, bottom: 16)
                            .width(100.percent)
                    }
                }
                .backgroundColor(0xFFFFFF)
                .borderRadius(12)
                .margin(left: 16, right: 16)
            }
            .layoutWeight(1)
            .backgroundColor(0xF2F2F7)
            }

            if (this.showFileBrowser) {
                Column {
                    Blank()
                        .layoutWeight(1)
                        .onClick({ _ => this.showFileBrowser = false })
                    Column {
                        Row {
                            Text("Select MP3/OGG file")
                                .fontSize(18)
                                .fontWeight(FontWeight.Bold)
                            Blank().layoutWeight(1)
                            Text("✕")
                                .fontSize(20)
                                .onClick({ _ => this.showFileBrowser = false })
                        }
                        .width(100.percent)
                        .padding(16)
                        FileBrowser(
                            filesDir: getAppFilesDir(),
                            onSelect: { path: String, name: String, mime: String =>
                                this.onFileSelected(path, name, mime)
                            },
                            onClose: { => this.showFileBrowser = false }
                        )
                    }
                    .width(100.percent)
                    .height(400)
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(topLeft: 16, topRight: 16)
                }
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0x80000000)
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xF2F2F7)
        }
        .hideTitleBar(true)
    }
}
