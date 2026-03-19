package ohos_app_cangjie_entry.pages

/**
 * DebugAccountsPageArguments — 调试账户页导航参数
 *
 * 对应 iOS DebugAccountsControllerArguments
 * 用于多账户调试页面的导航参数
 */
public class DebugAccountsPageArguments {
    public var accountId: Int64 = 0
    public var showSwitchAccount: Bool = false

    public init() {}

    public init(accountId: Int64, showSwitchAccount: Bool) {
        this.accountId = accountId
        this.showSwitchAccount = showSwitchAccount
    }
}
