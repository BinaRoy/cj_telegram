package ohos_app_cangjie_entry.pages

/**
 * UpdateInfoPage 回调参数 (TUPDT-UI-1)
 *
 * 对应 iOS UpdateInfoControllerArguments
 * 持有页面所需的回调：openAppStorePage, onDismiss
 */
public class UpdateInfoPageArguments {
    public var onOpenAppStore: (String) -> Unit = { _: String => }
    public var onDismiss: () -> Unit = { => }
}
