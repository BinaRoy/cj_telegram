package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.core.storage.{getAuthStorage, getAppTheme, getChatBgCustomPath, getChatBgDisplayPath}
import ohos_app_cangjie_entry.services.{getAppFilesDir, getWallpaperBackgroundService}
import ohos_app_cangjie_entry.components.*
import kit.CoreFileKit.*
import std.collection.ArrayList

/**
 * Appearance Settings (Phase T4.4 + P4-8 — Persistent theme/text-size/animation)
 * 
 * Persists all settings via AuthStorage (Preferences API) and updates
 * the global AppTheme singleton so other pages reflect changes immediately.
 */
@Component
public class AppearanceSettingsPage {
    @Consume var pageStack: NavPathStack
    
    @State var selectedTheme: Int32 = 0  // 0=light, 1=dark, 2=system
    @State var textSize: Int32 = 16
    @State var animationsEnabled: Bool = true
    @State var chatBgPath: String = ""
    @State var showBgPhotoPicker: Bool = false
    
    protected override func aboutToAppear(): Unit {
        this.loadSettings()
    }
    
    private func loadSettings(): Unit {
        let storage = getAuthStorage()
        this.selectedTheme = storage.getAppearanceTheme()
        this.textSize = storage.getAppearanceTextSize()
        this.animationsEnabled = storage.getAnimationEnabled()
        this.chatBgPath = getChatBgCustomPath()
        Hilog.info(0, "CjTelegram", "[AppearanceSettings] Loaded: theme=${this.selectedTheme}, textSize=${this.textSize}, anim=${this.animationsEnabled}")
    }
    
    private func saveTheme(theme: Int32): Unit {
        let storage = getAuthStorage()
        storage.saveAppearanceTheme(theme)
        let appTheme = getAppTheme()
        appTheme.applyTheme(theme)
        Hilog.info(0, "CjTelegram", "[AppearanceSettings] Saved theme: ${theme}")
    }
    
    private func saveTextSize(size: Int32): Unit {
        let storage = getAuthStorage()
        storage.saveAppearanceTextSize(size)
        let appTheme = getAppTheme()
        appTheme.textSize = size
        Hilog.info(0, "CjTelegram", "[AppearanceSettings] Saved textSize: ${size}")
    }
    
    private func saveAnimation(enabled: Bool): Unit {
        let storage = getAuthStorage()
        storage.saveAnimationEnabled(enabled)
        let appTheme = getAppTheme()
        appTheme.animationEnabled = enabled
        Hilog.info(0, "CjTelegram", "[AppearanceSettings] Saved animation: ${enabled}")
    }

    private func saveChatBackground(path: String): Unit {
        let storage = getAuthStorage()
        storage.saveChatBackground(path)
        let appTheme = getAppTheme()
        appTheme.chatBackgroundPath = path
        Hilog.info(0, "CjTelegram", "[AppearanceSettings] Saved chat background: ${path}")
    }

    private func resetToDefaultBg(): Unit {
        this.saveChatBackground("")
        this.chatBgPath = ""
    }

    private func isDefaultBg(): Bool {
        let storage = getAuthStorage()
        return storage.getChatBackground().size == 0
    }

    private func getPreviewBgPath(): String {
        var path = ""
        if (this.chatBgPath.size > 0) { path = this.chatBgPath }
        else { path = getChatBgDisplayPath() }
        if (path.size > 0) { return "file://" + path }
        return ""
    }

    private func getWallpaperPreviewUri(): String {
        return getWallpaperBackgroundService().getVerifiedImageUri()
    }

    private func getWallpaperFallbackColor(): UInt32 {
        return getWallpaperBackgroundService().getFallbackColor()
    }

    private func applyCustomBg(srcPath: String): Unit {
        let cacheDir = getAppFilesDir() + "/chat_bg"
        try { FileIo.mkdir(cacheDir) } catch (_e: Exception) {}
        let dstPath = cacheDir + "/custom_bg.png"
        try {
            var realPath = srcPath
            if (realPath.startsWith("file://")) {
                realPath = realPath[7..]
            }
            let srcFile = FileIo.open(realPath, mode: 0o0)
            let stat = FileIo.stat(realPath)
            if (stat.size > 0) {
                let buffer = Array<Byte>(stat.size, repeat: 0)
                let _ = FileIo.read(srcFile.fd, buffer)
                FileIo.close(srcFile)
                let dstFile = FileIo.open(dstPath, mode: 0o1101)
                FileIo.write(dstFile.fd, buffer)
                FileIo.close(dstFile)
                this.saveChatBackground(dstPath)
                this.chatBgPath = dstPath
                Hilog.info(0, "CjTelegram", "[AppearanceSettings] Custom bg applied: ${dstPath}")
            } else {
                FileIo.close(srcFile)
            }
        } catch (e: Exception) {
            Hilog.info(0, "CjTelegram", "[AppearanceSettings] Failed to apply custom bg: ${e}")
        }
    }
    
    public func build() {
        NavDestination() {
        Stack {
        Column {
            // Navigation bar
            Row {
                Text("← Back")
                    .fontSize(16)
                    .fontColor(0x317AFF)
                    .onClick({ evt => this.pageStack.pop() })
                Blank().layoutWeight(1)
                Text("Appearance")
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
                    // COLOR THEME
                    Text("COLOR THEME")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 16, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Row {
                            Text("☀️")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("Light")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            if (this.selectedTheme == 0) {
                                Text("✓")
                                    .fontSize(20)
                                    .fontColor(0x317AFF)
                            }
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.selectedTheme = 0
                            this.saveTheme(0)
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)
                        
                        Row {
                            Text("🌙")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("Dark")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            if (this.selectedTheme == 1) {
                                Text("✓")
                                    .fontSize(20)
                                    .fontColor(0x317AFF)
                            }
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.selectedTheme = 1
                            this.saveTheme(1)
                        })
                        
                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)
                        
                        Row {
                            Text("🔄")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("System")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            if (this.selectedTheme == 2) {
                                Text("✓")
                                    .fontSize(20)
                                    .fontColor(0x317AFF)
                            }
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.selectedTheme = 2
                            this.saveTheme(2)
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16)
                    
                    // TEXT SIZE
                    Text("TEXT SIZE")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Row {
                            Text("A")
                                .fontSize(13)
                                .fontColor(0x8E8E93)
                            
                            Slider(value: Float64(this.textSize), min: 12.0, max: 24.0, step: 1.0)
                                .layoutWeight(1)
                                .margin(left: 8, right: 8)
                                .blockColor(0x317AFF)
                                .trackColor(0xE5E5EA)
                                .selectedColor(0x317AFF)
                                .onChange({ value: Float64, mode: SliderChangeMode =>
                                    this.textSize = Int32(value)
                                    this.saveTextSize(this.textSize)
                                })
                            
                            Text("A")
                                .fontSize(24)
                                .fontColor(0x000000)
                        }
                        .width(100.percent)
                        .padding(left: 16, right: 16, top: 12, bottom: 12)
                        
                        Text("Current size: ${this.textSize}pt")
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                            .padding(left: 16, bottom: 12)
                            .width(100.percent)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16)
                    
                    // Preview
                    Text("PREVIEW")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Text("Hello! This is a preview of your text size (${this.textSize}pt).")
                            .fontSize(Int64(this.textSize))
                            .fontColor(0x000000)
                            .padding(left: 16, right: 16, top: 16, bottom: 16)
                            .width(100.percent)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16)
                    
                    // ANIMATIONS
                    Text("ANIMATIONS")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)
                    
                    Column {
                        Row {
                            Text("Enable Animations")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Toggle(ToggleType.Switch, isOn: this.animationsEnabled)
                                .selectedColor(0x34C759)
                                .onChange({ isOn: Bool =>
                                    this.animationsEnabled = isOn
                                    this.saveAnimation(isOn)
                                })
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16)

                    // CHAT BACKGROUND
                    Text("CHAT BACKGROUND")
                        .fontSize(13)
                        .fontColor(0x8E8E93)
                        .margin(left: 16, top: 24, bottom: 8)
                        .width(100.percent)

                    Column {
                        // Background preview (WallpaperBackgroundService — WBGN-INT-1)
                        Row {
                            Column {
                                if (this.getWallpaperPreviewUri().size > 0) {
                                    Image(this.getWallpaperPreviewUri())
                                        .width(80)
                                        .height(120)
                                        .objectFit(ImageFit.Cover)
                                        .borderRadius(8)
                                } else {
                                    Column {}
                                        .width(80)
                                        .height(120)
                                        .borderRadius(8)
                                        .backgroundColor(this.getWallpaperFallbackColor())
                                }
                            }
                            .width(80)
                            .height(120)
                            .borderRadius(8)
                            .margin(right: 16)

                            Column {
                                Text("Current Background")
                                    .fontSize(17)
                                    .fontColor(0x000000)
                                    .fontWeight(FontWeight.Medium)

                                Text(if (this.isDefaultBg()) { "Default" } else { "Custom" })
                                    .fontSize(14)
                                    .fontColor(0x8E8E93)
                                    .margin(top: 4)
                            }
                            .alignItems(HorizontalAlign.Start)
                            .layoutWeight(1)
                        }
                        .width(100.percent)
                        .padding(left: 16, right: 16, top: 16, bottom: 16)

                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 16)

                        // Reset to default
                        Row {
                            Text("🖼")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("Set Default Background")
                                .fontSize(17)
                                .fontColor(0x317AFF)
                                .layoutWeight(1)
                            if (this.isDefaultBg()) {
                                Text("✓")
                                    .fontSize(20)
                                    .fontColor(0x317AFF)
                            }
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.resetToDefaultBg()
                        })

                        Divider().color(0xE5E5EA).strokeWidth(1).margin(left: 48)

                        // Choose from gallery
                        Row {
                            Text("📷")
                                .fontSize(20)
                                .margin(right: 12)
                            Text("Choose from Gallery")
                                .fontSize(17)
                                .fontColor(0x000000)
                                .layoutWeight(1)
                            Text(">")
                                .fontSize(16)
                                .fontColor(0xC7C7CC)
                        }
                        .width(100.percent)
                        .height(56)
                        .padding(left: 16, right: 16)
                        .onClick({ evt =>
                            this.showBgPhotoPicker = true
                        })
                    }
                    .backgroundColor(0xFFFFFF)
                    .borderRadius(12)
                    .margin(left: 16, right: 16, bottom: 32)
                }
            }
            .layoutWeight(1)
            .backgroundColor(0xF2F2F7)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xF2F2F7)

        // Photo picker overlay for choosing custom background
        if (this.showBgPhotoPicker) {
            Column {}
                .width(100.percent)
                .height(100.percent)
                .backgroundColor(0x80000000)
                .onClick({ evt =>
                    this.showBgPhotoPicker = false
                })

            Column {
                PhotoPicker(
                    maxSelect: 1,
                    onSelect: { photos: ArrayList<SelectedPhoto> =>
                        this.showBgPhotoPicker = false
                        if (!photos.isEmpty()) {
                            this.applyCustomBg(photos[0].uri)
                        }
                    },
                    onClose: { =>
                        this.showBgPhotoPicker = false
                    }
                )
            }
            .width(100.percent)
            .position(x: 0, y: 30.percent)
        }
        }
        .width(100.percent)
        .height(100.percent)
        }
        .hideTitleBar(true)
    }
}
