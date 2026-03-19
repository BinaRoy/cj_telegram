package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.getAppFilesDir
import ohos_app_cangjie_entry.core.storage.getAuthStorage
import ohos_app_cangjie_entry.core.storage.getDownloadPolicy
import kit.CoreFileKit.*
import std.sync.*
import std.collection.ArrayList

/**
 * Data and Storage Settings (Phase T4.3 + P4-9 — Persistent download settings)
 * 
 * All toggles are persisted to AuthStorage (HarmonyOS Preferences).
 * A global DownloadPolicy singleton lets FileDownloadService check the current settings.
 */
@Component
public class DataStorageSettingsPage {
    @Consume var pageStack: NavPathStack
    
    @State var autoDownloadPhotos: Bool = true
    @State var autoDownloadVideos: Bool = false
    @State var autoDownloadFiles: Bool = false
    @State var saveToGallery: Bool = false
    @State var dataSaving: Bool = false
    @State var isClearing: Bool = false
    @State var clearResult: String = ""
    @State var cacheSize: String = ""

    protected override func aboutToAppear(): Unit {
        this.loadSettings()
        this.calculateCacheSize()
    }

    private func loadSettings(): Unit {
        let storage = getAuthStorage()
        this.autoDownloadPhotos = storage.getDownloadPhotos()
        this.autoDownloadVideos = storage.getDownloadVideos()
        this.autoDownloadFiles = storage.getDownloadFiles()
        this.saveToGallery = storage.getSaveToGallery()
        this.dataSaving = storage.getDataSaving()
        // Sync global policy
        let policy = getDownloadPolicy()
        policy.autoPhotos = this.autoDownloadPhotos
        policy.autoVideos = this.autoDownloadVideos
        policy.autoFiles = this.autoDownloadFiles
        policy.dataSaving = this.dataSaving
        Hilog.info(0, "CjTelegram", "[DataStorage] Loaded settings: photos=${this.autoDownloadPhotos}, videos=${this.autoDownloadVideos}, files=${this.autoDownloadFiles}")
    }

    private func saveToggle(key: String, value: Bool): Unit {
        let storage = getAuthStorage()
        let policy = getDownloadPolicy()
        match (key) {
            case "photos" =>
                storage.saveDownloadPhotos(value)
                policy.autoPhotos = value
            case "videos" =>
                storage.saveDownloadVideos(value)
                policy.autoVideos = value
            case "files" =>
                storage.saveDownloadFiles(value)
                policy.autoFiles = value
            case "gallery" =>
                storage.saveSaveToGallery(value)
            case "datasaving" =>
                storage.saveDataSaving(value)
                policy.dataSaving = value
            case _ => ()
        }
        Hilog.info(0, "CjTelegram", "[DataStorage] Saved ${key}=${value}")
    }

    private func calculateCacheSize(): Unit {
        let _ = spawn {
            let filesDir = getAppFilesDir()
            var resultStr: String = "Unknown"
            if (filesDir.size > 0) {
                var totalBytes: Int64 = 0
                let subDirs = ["photos", "videos", "documents", "voice", "stickers", "gifs", "thumbs"]
                for (subDir in subDirs) {
                    let dirPath = "${filesDir}/${subDir}"
                    try {
                        let entries = FileIo.listFile(dirPath)
                        for (entry in entries) {
                            let fullPath = "${dirPath}/${entry}"
                            try {
                                let stat = FileIo.stat(fullPath)
                                totalBytes = totalBytes + stat.size
                            } catch (_e: Exception) {}
                        }
                    } catch (_e: Exception) {}
                }
                if (totalBytes < 1024) {
                    resultStr = "${totalBytes} B"
                } else if (totalBytes < 1024 * 1024) {
                    resultStr = "${totalBytes / 1024} KB"
                } else {
                    resultStr = "${totalBytes / (1024 * 1024)} MB"
                }
            }
            let rs = resultStr
            launch { this.cacheSize = rs }
        }
    }

    private func clearCache(): Unit {
        if (this.isClearing) { return }
        this.isClearing = true
        this.clearResult = ""
        let _ = spawn {
            let filesDir = getAppFilesDir()
            if (filesDir.size == 0) {
                launch {
                    this.clearResult = "Error: no files directory"
                    this.isClearing = false
                }
                return
            }
            var deletedCount: Int64 = 0
            let subDirs = ["photos", "videos", "documents", "voice", "stickers"]
            for (subDir in subDirs) {
                let dirPath = "${filesDir}/${subDir}"
                try {
                    let entries = FileIo.listFile(dirPath)
                    for (entry in entries) {
                        let fullPath = "${dirPath}/${entry}"
                        try {
                            FileIo.unlink(fullPath)
                            deletedCount = deletedCount + 1
                        } catch (_e: Exception) {}
                    }
                } catch (_e: Exception) {
                    // Directory may not exist
                }
            }
            let cnt = deletedCount
            launch {
                this.clearResult = "Cleared ${cnt} cached files"
                this.isClearing = false
                this.cacheSize = "0 B"
            }
            Hilog.info(0, "CjTelegram", "[DataStorage] Cache cleared: ${deletedCount} files")
        }
    }
    
    public func build() {
        NavDestination() {
        Column {
            // Navigation bar
            Row {
                Text("← Back")
                    .fontSize(16)
                    .fontColor(0x317AFF)
                    .onClick({ evt => this.pageStack.pop() })
                Blank().layoutWeight(1)
                Text("Data and Storage")
                    .fontSize(18)
                    .fontWeight(FontWeight.Bold)
                Blank().layoutWeight(1)
                Row { }.width(60)
            }
            .width(100.percent)
            .height(56)
            .padding(left: 16, right: 16)
            .backgroundColor(0xFFFFFF)
            .alignItems(VerticalAlign.Center)
            
            Scroll {
                Column {
                    // STORAGE USAGE
                    Text("STORAGE USAGE")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 16, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Row {
                            Text("💾")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("Cache Size")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text(if (this.cacheSize.size > 0) { this.cacheSize } else { "Calculating..." })
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)

                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)

                        Row {
                            Text("🧹")
                                .fontSize(20)
                                .margin(right: 12)
                            Text(if (this.isClearing) { "Clearing..." } else { "Clear Cache" })
                                .fontSize(17)
                                .fontColor(if (this.isClearing) { 0x8E8E93 } else { 0xFF3B30 })
                                .layoutWeight(1)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt => this.clearCache() })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16)
                    
                    if (this.clearResult.size > 0) {
                        Text(this.clearResult)
                            .fontSize(13)
                            .fontColor(0x34C759)
                            .margin(left: 16, top: 8)
                            .width(100.percent)
                    }
                    
                    Text("This will clear all cached media files including photos, videos, and documents.")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, right: 16, top: 8)
                        .width(100.percent)
                    
                    // AUTO-DOWNLOAD MEDIA
                    Text("AUTO-DOWNLOAD MEDIA")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Row {
                            Text("Photos")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.autoDownloadPhotos)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.autoDownloadPhotos = isOn
                                    this.saveToggle("photos", isOn)
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        Row {
                            Text("Videos")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.autoDownloadVideos)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.autoDownloadVideos = isOn
                                    this.saveToggle("videos", isOn)
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        Row {
                            Text("Files")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.autoDownloadFiles)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.autoDownloadFiles = isOn
                                    this.saveToggle("files", isOn)
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16)
                    
                    // OTHER
                    Text("OTHER")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Row {
                            Text("Save to Gallery")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.saveToGallery)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.saveToGallery = isOn
                                    this.saveToggle("gallery", isOn)
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)
                        
                        Row {
                            Text("Data Saving")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.dataSaving)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.dataSaving = isOn
                                    this.saveToggle("datasaving", isOn)
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16, bottom: 32)
                    
                    Text("When enabled, Telegram will use less data for voice calls and auto-download fewer media files.")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, right: 16, bottom: 32)
                        .width(100.percent)
                }
            }
            .layoutWeight(1)
            .backgroundColor(0xF2F2F7)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xF2F2F7)
        }
        .hideTitleBar(true)
    }
}
