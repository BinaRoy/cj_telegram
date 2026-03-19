package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*

/**
 * AttachmentPanel — 附件选择面板组件（Phase H6 增强版）
 * 
 * 对应 TelegramHarmony AttachmentPanel.ets (133 行)
 * 对应 Telegram-iOS ChatTextInputMediaRecordingButton + AttachmentPanel
 * 
 * 功能:
 * - 7 种附件类型: Camera, Photo, Video, File, Location, Contact, Poll
 * - iOS 风格 2 行 × 4 列彩色图标网格
 * - 点击选项回调到 ChatRoomPage
 * - 语音消息录制入口
 */
@Component
public class AttachmentPanel {
    // 选择回调
    public var onSelectCamera: () -> Unit = { => }
    public var onSelectPhoto: () -> Unit = { => }
    public var onSelectVideo: () -> Unit = { => }
    public var onSelectFile: () -> Unit = { => }
    public var onSelectLocation: () -> Unit = { => }
    public var onSelectContact: () -> Unit = { => }
    public var onSelectPoll: () -> Unit = { => }
    public var onSelectVoice: () -> Unit = { => }
    public var onSelectVideoNote: () -> Unit = { => }
    public var onClose: () -> Unit = { => }
    
    public func build() {
        Column {
            // 拖动条
            Row {
                Column {}
                    .width(36)
                    .height(4)
                    .backgroundColor(0xD1D1D6)
                    .borderRadius(2)
            }
            .width(100.percent)
            .justifyContent(FlexAlign.Center)
            .padding(top: 8, bottom: 16)
            
            // ==================== 第一行：Camera, Photo, Video, File ====================
            Row {
                // 📷 Camera
                Column {
                    Column {
                        Text("📷")
                            .fontSize(28)
                    }
                    .width(56)
                    .height(56)
                    .backgroundColor(0xFF2D55)
                    .borderRadius(16)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    
                    Text("Camera")
                        .fontSize(12)
                        .fontColor(0x8E8E93)
                        .margin(top: 8)
                }
                .onClick({ evt =>
                    this.onSelectCamera()
                })
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
                
                // 🖼 Photo
                Column {
                    Column {
                        Text("🖼")
                            .fontSize(28)
                    }
                    .width(56)
                    .height(56)
                    .backgroundColor(0x0088CC)
                    .borderRadius(16)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    
                    Text("Photo")
                        .fontSize(12)
                        .fontColor(0x8E8E93)
                        .margin(top: 8)
                }
                .onClick({ evt =>
                    this.onSelectPhoto()
                })
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
                
                // 🎬 Video
                Column {
                    Column {
                        Text("🎬")
                            .fontSize(28)
                    }
                    .width(56)
                    .height(56)
                    .backgroundColor(0x5856D6)
                    .borderRadius(16)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    
                    Text("Video")
                        .fontSize(12)
                        .fontColor(0x8E8E93)
                        .margin(top: 8)
                }
                .onClick({ evt =>
                    this.onSelectVideo()
                })
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
                
                // 📄 File
                Column {
                    Column {
                        Text("📄")
                            .fontSize(28)
                    }
                    .width(56)
                    .height(56)
                    .backgroundColor(0xFF9500)
                    .borderRadius(16)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    
                    Text("File")
                        .fontSize(12)
                        .fontColor(0x8E8E93)
                        .margin(top: 8)
                }
                .onClick({ evt =>
                    this.onSelectFile()
                })
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
            }
            .width(100.percent)
            .padding(left: 16, right: 16, bottom: 16)
            
            // ==================== 第二行：Location, Contact, Poll, Voice ====================
            Row {
                // 📍 Location
                Column {
                    Column {
                        Text("📍")
                            .fontSize(28)
                    }
                    .width(56)
                    .height(56)
                    .backgroundColor(0x34C759)
                    .borderRadius(16)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    
                    Text("Location")
                        .fontSize(12)
                        .fontColor(0x8E8E93)
                        .margin(top: 8)
                }
                .onClick({ evt =>
                    this.onSelectLocation()
                })
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
                
                // ⭕ Video Note (圆形视频消息)
                Column {
                    Column {
                        Text("⭕")
                            .fontSize(28)
                    }
                    .width(56)
                    .height(56)
                    .backgroundColor(0x007AFF)
                    .borderRadius(28)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    
                    Text("Video Note")
                        .fontSize(12)
                        .fontColor(0x8E8E93)
                        .margin(top: 8)
                }
                .onClick({ evt =>
                    this.onSelectVideoNote()
                })
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
                
                // 📊 Poll
                Column {
                    Column {
                        Text("📊")
                            .fontSize(28)
                    }
                    .width(56)
                    .height(56)
                    .backgroundColor(0xAF52DE)
                    .borderRadius(16)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    
                    Text("Poll")
                        .fontSize(12)
                        .fontColor(0x8E8E93)
                        .margin(top: 8)
                }
                .onClick({ evt =>
                    this.onSelectPoll()
                })
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
                
                // 🎤 Voice
                Column {
                    Column {
                        Text("🎤")
                            .fontSize(28)
                    }
                    .width(56)
                    .height(56)
                    .backgroundColor(0xFF3B30)
                    .borderRadius(16)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                    
                    Text("Voice")
                        .fontSize(12)
                        .fontColor(0x8E8E93)
                        .margin(top: 8)
                }
                .onClick({ evt =>
                    this.onSelectVoice()
                })
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Center)
            }
            .width(100.percent)
            .padding(left: 16, right: 16, bottom: 20)
            
            // 取消按钮
            Button("Cancel")
                .width(90.percent)
                .height(50)
                .fontSize(17)
                .fontColor(0x0088CC)
                .backgroundColor(0xF2F2F7)
                .borderRadius(12)
                .margin(bottom: 16)
                .onClick({ evt =>
                    this.onClose()
                })
        }
        .width(100.percent)
        .backgroundColor(0xFFFFFF)
        .borderRadius(topLeft: 16, topRight: 16)
    }
}
