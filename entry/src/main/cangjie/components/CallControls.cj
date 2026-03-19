package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*

/**
 * 通话控制按钮组件 (Phase K6)
 * 
 * 对应 iOS CallControllerButtonsNode
 * 提供通话中的控制按钮：静音、扬声器、视频、挂断等
 * 
 * 注意：因跨包 @Component 宏问题，这些作为独立辅助函数供内联使用
 */

/**
 * 获取控制按钮的 emoji 图标
 */
public func getCallControlIcon(controlType: String, isActive: Bool): String {
    if (controlType == "mute") {
        return if (isActive) { "🔇" } else { "🎤" }
    }
    if (controlType == "speaker") {
        return if (isActive) { "🔊" } else { "🔈" }
    }
    if (controlType == "video") {
        return if (isActive) { "📹" } else { "📷" }
    }
    if (controlType == "flip") {
        return "🔄"
    }
    if (controlType == "end") {
        return "📞"
    }
    return "⚙️"
}

/**
 * 获取控制按钮标签
 */
public func getCallControlLabel(controlType: String): String {
    if (controlType == "mute") { return "Mute" }
    if (controlType == "speaker") { return "Speaker" }
    if (controlType == "video") { return "Video" }
    if (controlType == "flip") { return "Flip" }
    if (controlType == "end") { return "End" }
    return ""
}

/**
 * 获取控制按钮背景色
 */
public func getCallControlBgColor(controlType: String, isActive: Bool): Int64 {
    if (controlType == "end") {
        return 0xFF3B30  // 红色挂断按钮
    }
    if (isActive) {
        return 0xFFFFFF  // 激活状态白色
    }
    return 0x40FFFFFF  // 半透明白色
}

/**
 * 获取控制按钮文字色
 */
public func getCallControlTextColor(controlType: String, isActive: Bool): Int64 {
    if (controlType == "end") {
        return 0xFFFFFF  // 白色
    }
    if (isActive) {
        return 0x317AFF  // 蓝色
    }
    return 0xFFFFFF  // 白色
}
