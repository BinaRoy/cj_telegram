package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.{getPendingLanguagePreviewIdentifier, setPendingLanguagePreviewIdentifier}
import ohos_app_cangjie_entry.core.storage.{getAuthStorage, getI18n}
import ohos_app_cangjie_entry.components.LanguageLinkPreviewComponent

/**
 * LanguageLinkPreviewPage — 语言包链接预览页面
 *
 * 对应 iOS LanguageLinkPreviewController
 * 展示 t.me/setlanguage/xxx 链接的语言包预览，支持切换语言
 */
@Component
public class LanguageLinkPreviewPage {
    @Consume var pageStack: NavPathStack

    @State var identifier: String = ""

    protected override func aboutToAppear(): Unit {
        this.identifier = getPendingLanguagePreviewIdentifier()
        if (this.identifier.size == 0) {
            this.identifier = "en"
        }
        Hilog.info(0, "CjTelegram", "[LanguageLinkPreviewPage] identifier loaded")
    }

    private func handleClose(): Unit {
        setPendingLanguagePreviewIdentifier("")
        this.pageStack.pop()
    }

    private func handleApply(langCode: String): Unit {
        let storage = getAuthStorage()
        storage.saveLangCode(langCode)
        let i18n = getI18n()
        i18n.langCode = langCode
        if (langCode == "en") {
            i18n.loadDefaults()
        }
        Hilog.info(0, "CjTelegram", "[LanguageLinkPreviewPage] Applied language")
        setPendingLanguagePreviewIdentifier("")
        this.pageStack.pop()
    }

    public func build() {
        NavDestination() {
            Column {
                Row {
                    Text("←")
                        .fontSize(20)
                        .fontColor(0x007AFF)
                        .onClick({ _evt => this.handleClose() })
                    Blank().layoutWeight(1)
                    Text("Language Preview")
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0x000000)
                    Blank().layoutWeight(1)
                    Row { }.width(40)
                }
                .width(100.percent)
                .height(56)
                .padding(left: 16, right: 16)
                .backgroundColor(0xFFFFFF)
                .alignItems(VerticalAlign.Center)

                Column {
                    LanguageLinkPreviewPageNode(
                        identifier: this.identifier,
                        onClose: { => this.handleClose() },
                        onApply: { code: String => this.handleApply(code) },
                        onOpenUrl: { _url: String => }
                    )
                }
                .layoutWeight(1)
                .width(100.percent)
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xF2F2F7)
        }
        .hideTitleBar(true)
    }
}
