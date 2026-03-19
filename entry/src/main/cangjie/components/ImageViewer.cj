package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import kit.CoreFileKit.*
import std.collection.ArrayList
import std.sync.*
import ohos_app_cangjie_entry.services.getAppFilesDir

/**
 * ImageViewer — 全屏图片查看器（Phase H2）
 * 
 * 对应 TelegramHarmony ImageViewer.ets (255 行)
 * 对应 Telegram-iOS GalleryController (全屏媒体查看器)
 * 
 * 功能:
 * - 全屏黑色背景查看图片
 * - Swiper 支持多图滑动浏览
 * - 双击缩放（1x ↔ 2x）
 * - 顶部工具栏（关闭、图片计数）
 * - 底部工具栏（分享、保存）
 * - 图片说明文字
 * - 保存到本地
 */

/**
 * 图片数据项
 */
public class ImageItem {
    public var url: String = ""
    public var width: Int32 = 0
    public var height: Int32 = 0
    public var caption: String = ""
    public var photoId: Int64 = 0
    
    public init() {}
    
    public init(url!: String, photoId!: Int64 = 0, caption!: String = "") {
        this.url = url
        this.photoId = photoId
        this.caption = caption
    }
}

@Component
public class ImageViewer {
    // 图片列表
    public var images: ArrayList<ImageItem> = ArrayList<ImageItem>()
    // 初始显示索引
    public var initialIndex: Int64 = 0
    // 关闭回调
    public var onClose: () -> Unit = { => }
    
    // 当前显示索引
    @State var displayIndex: Int64 = 0
    // 缩放比例
    @State var zoomScale: Float64 = 1.0
    // 是否显示控制栏
    @State var showControls: Bool = true
    // 保存状态提示
    @State var saveStatus: String = ""
    // Swiper 控制器
    private let swiperController = SwiperController()
    
    protected override func aboutToAppear(): Unit {
        this.displayIndex = this.initialIndex
    }
    
    /**
     * 切换控制栏显示
     */
    private func toggleControls() {
        this.showControls = !this.showControls
    }
    
    /**
     * 双击缩放
     */
    private func handleDoubleTap() {
        if (this.zoomScale > 1.0) {
            this.zoomScale = 1.0
        } else {
            this.zoomScale = 2.0
        }
    }
    
    /**
     * 获取当前图片的说明文字
     * 不能在 build 中使用 let，所以抽出为辅助方法
     */
    private func getCurrentCaption(): String {
        if (this.displayIndex >= 0 && this.displayIndex < this.images.size) {
            return this.images[this.displayIndex].caption
        }
        return ""
    }
    
    /**
     * 保存当前图片到 saved_photos 目录
     */
    private func saveCurrentImage() {
        if (this.displayIndex < 0 || this.displayIndex >= this.images.size) { return }
        let currentImage = this.images[this.displayIndex]
        
        var srcPath = currentImage.url
        if (srcPath.startsWith("file://")) {
            srcPath = srcPath[7..]
        }
        
        let filesDir = getAppFilesDir()
        if (filesDir.isEmpty()) {
            this.saveStatus = "Save failed: no storage"
            return
        }
        
        let saveDir = filesDir + "/saved_photos"
        try { FileIo.mkdir(saveDir) } catch (_e: Exception) {}
        
        let idStr = if (currentImage.photoId != 0) { "${currentImage.photoId}" } else { "${this.displayIndex}" }
        let fileName = "saved_${idStr}.jpg"
        let destPath = saveDir + "/" + fileName
        
        try {
            var exists = false
            try { exists = FileIo.access(destPath) } catch (_e: Exception) {}
            if (exists) {
                this.saveStatus = "Already saved"
                return
            }
            FileIo.copyFile(srcPath, destPath, mode: 0)
            this.saveStatus = "Saved!"
            Hilog.info(0, "CjTelegram", "[ImageViewer] Saved to: ${destPath}")
        } catch (e: Exception) {
            this.saveStatus = "Save failed"
            Hilog.info(0, "CjTelegram", "[ImageViewer] Save error: ${e}")
        }
        
        // 3秒后清除提示
        spawn {
            sleep(Duration.second * 3)
            launch { this.saveStatus = "" }
        }
    }
    
    public func build() {
        Stack {
            // 黑色背景
            Column {}
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0x000000)
            
            // 图片滑动容器
            if (this.images.size == 1) {
                // 单图模式
                Image(this.images[0].url)
                    .width(100.percent)
                    .height(100.percent)
                    .objectFit(ImageFit.Contain)
                    .onClick({ evt =>
                        this.toggleControls()
                    })
            } else {
                // 多图模式 — 使用 Swiper
                Swiper(controller: this.swiperController) {
                    ForEach(this.images.toArray(), { imageItem: ImageItem, index: Int64 =>
                        Stack {
                            Image(imageItem.url)
                                .width(100.percent)
                                .height(100.percent)
                                .objectFit(ImageFit.Contain)
                        }
                        .width(100.percent)
                        .height(100.percent)
                        .onClick({ evt =>
                            this.toggleControls()
                        })
                    })
                }
                .index(UInt32(this.initialIndex))
                .indicator(false)
                .loop(false)
                .onChange({ index: Int32 =>
                    this.displayIndex = Int64(index)
                    this.zoomScale = 1.0
                })
                .width(100.percent)
                .height(100.percent)
            }
            
            // ==================== 顶部控制栏 ====================
            if (this.showControls) {
                Row {
                    // 关闭按钮
                    Text("✕")
                        .fontSize(20)
                        .fontColor(0xFFFFFF)
                        .width(44)
                        .height(44)
                        .textAlign(TextAlign.Center)
                        .backgroundColor(0x80000000)
                        .borderRadius(22)
                        .onClick({ evt =>
                            this.onClose()
                        })
                    
                    // 图片计数
                    if (this.images.size > 1) {
                        Text("${this.displayIndex + 1} / ${this.images.size}")
                            .fontSize(16)
                            .fontColor(0xFFFFFF)
                            .margin(left: 16)
                    }
                    
                    Blank()
                }
                .width(100.percent)
                .padding(left: 16, right: 16, top: 52)
                .position(x: 0, y: 0)
            }
            
            // ==================== 底部控制栏 ====================
            if (this.showControls) {
                Column {
                    // 图片说明
                    if (this.getCurrentCaption().size > 0) {
                        Text(this.getCurrentCaption())
                            .fontSize(14)
                            .fontColor(0xFFFFFF)
                            .maxLines(2)
                            .padding(left: 16, right: 16, bottom: 12)
                    }
                    
                    // 操作按钮
                    Row {
                        // 分享按钮
                        Column {
                            Text("↗")
                                .fontSize(22)
                                .fontColor(0xFFFFFF)
                            Text("Share")
                                .fontSize(12)
                                .fontColor(0xFFFFFF)
                                .margin(top: 4)
                        }
                        .padding(left: 20, right: 20, top: 12, bottom: 12)
                        .backgroundColor(0x80000000)
                        .borderRadius(12)
                        .alignItems(HorizontalAlign.Center)
                        .onClick({ evt =>
                            Hilog.info(0, "CjTelegram", "[ImageViewer] Share tapped")
                        })
                        
                        // 保存按钮
                        Column {
                            Text("⬇")
                                .fontSize(22)
                                .fontColor(0xFFFFFF)
                            Text("Save")
                                .fontSize(12)
                                .fontColor(0xFFFFFF)
                                .margin(top: 4)
                        }
                        .padding(left: 20, right: 20, top: 12, bottom: 12)
                        .backgroundColor(0x80000000)
                        .borderRadius(12)
                        .alignItems(HorizontalAlign.Center)
                        .margin(left: 24)
                        .onClick({ evt =>
                            this.saveCurrentImage()
                        })
                    }
                    .width(100.percent)
                    .justifyContent(FlexAlign.Center)
                }
                .width(100.percent)
                .padding(bottom: 48)
                .position(x: 0, y: 80.percent)
            }
            
            // 保存状态提示
            if (this.saveStatus.size > 0) {
                Text(this.saveStatus)
                    .fontSize(14)
                    .fontColor(0xFFFFFF)
                    .padding(left: 16, right: 16, top: 8, bottom: 8)
                    .backgroundColor(0x99000000)
                    .borderRadius(8)
                    .position(x: 35.percent, y: 45.percent)
            }
            
            // 底部指示点（多图时显示）
            if (this.showControls && this.images.size > 1) {
                Row {
                    ForEach(this.images.toArray(), { _img: ImageItem, idx: Int64 =>
                        Column {}
                            .width(if (idx == this.displayIndex) { 16 } else { 8 })
                            .height(8)
                            .backgroundColor(if (idx == this.displayIndex) { 0xFFFFFF } else { 0x80FFFFFF })
                            .borderRadius(4)
                            .margin(left: if (idx > 0) { 6 } else { 0 })
                    })
                }
                .position(x: 0, y: 92.percent)
                .width(100.percent)
                .justifyContent(FlexAlign.Center)
            }
        }
        .width(100.percent)
        .height(100.percent)
    }
}
