package ohos_app_cangjie_entry.pages

import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.getDebugSettingsService

/**
 * DebugPageMailComposeDelegate — 调试页邮件撰写委托
 *
 * 对应 iOS DebugControllerMailComposeDelegate
 * 提供将调试日志通过邮件导出的能力（鸿蒙上可简化为复制到剪贴板或分享）
 */
public class DebugPageMailComposeDelegate {

    /**
     * 获取可导出的日志内容，供分享/复制使用
     */
    public func getExportableLogContent(): String {
        return getDebugSettingsService().exportLogs()
    }

    /**
     * 触发分享/复制操作（由调用方实现具体逻辑）
     */
    public func composeMailWithLogs(): Unit {
        let content = this.getExportableLogContent()
        Hilog.info(0, "CjTelegram", "[DebugMailCompose] Log content length: ${content.size}")
    }
}
