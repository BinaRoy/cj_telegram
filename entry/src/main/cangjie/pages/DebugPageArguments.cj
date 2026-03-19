package ohos_app_cangjie_entry.pages

/**
 * DebugPageArguments — 调试页导航参数
 *
 * 对应 iOS DebugControllerArguments
 * 用于 Navigation 传递到 DebugSettingsPage 的可选参数
 */
public class DebugPageArguments {
    public var showLogExportOnAppear: Bool = false
    public var initialSection: String = ""

    public init() {}

    public init(showLogExport: Bool, section: String) {
        this.showLogExportOnAppear = showLogExport
        this.initialSection = section
    }
}
