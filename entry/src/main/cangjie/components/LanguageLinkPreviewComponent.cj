package ohos_app_cangjie_entry.components

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.{getLanguageLinkPreviewService, LocalizationPreviewInfo}
import std.collection.{ArrayList, HashMap}

/**
 * LanguageLinkPreviewComponent — 语言包链接预览组件
 *
 * 对应 iOS LanguageLinkPreviewContentNode
 * 展示语言包预览：标题、完成度、示例翻译字符串
 *
 * 用法：传入 identifier（来自 t.me/setlanguage/xxx），通过 onClose/onApply 回调处理
 */
@Component
public class LanguageLinkPreviewComponent {
    public var identifier: String = ""
    public var onClose: () -> Unit = { => }
    public var onApply: (String) -> Unit = { _: String => }
    public var onOpenUrl: (String) -> Unit = { _: String => }

    @State var previewInfo: Option<LocalizationPreviewInfo> = None<LocalizationPreviewInfo>
    @State var isLoading: Bool = true
    @State var errorMessage: String = ""

    protected override func aboutToAppear(): Unit {
        this.loadPreview()
    }

    private func loadPreview(): Unit {
        if (this.identifier.size == 0) {
            this.errorMessage = "No language identifier"
            this.isLoading = false
            return
        }
        this.isLoading = true
        this.errorMessage = ""
        let id = this.identifier
        spawn {
            let service = getLanguageLinkPreviewService()
            let result = service.requestPreview(id)
            launch {
                this.isLoading = false
                match (result) {
                    case Some(info) =>
                        this.previewInfo = Some(info)
                    case None =>
                        this.errorMessage = "Language not supported"
                        this.previewInfo = None
                }
            }
        }
    }

    private func getCompletionScore(): Int32 {
        match (this.previewInfo) {
            case Some(info) =>
                if (info.totalStringCount <= 0) {
                    return 100
                }
                let score = info.translatedStringCount * 100 / info.totalStringCount
                if (score > 100) {
                    return 100
                }
                return score
            case None =>
                return 0
        }
    }

    private func getTitleText(): String {
        match (this.previewInfo) {
            case Some(info) =>
                if (info.totalStringCount == 0) {
                    return "Insufficient data"
                }
                return "Change language to " + info.title
            case None =>
                return ""
        }
    }

    private func getBodyText(): String {
        match (this.previewInfo) {
            case Some(info) =>
                if (info.totalStringCount == 0) {
                    return "This language pack does not have enough translations: " + info.title
                }
                if (info.isOfficial) {
                    return info.title + " is an official Telegram language."
                }
                let score = this.getCompletionScore()
                return info.title + " is a community translation. " + "${score}" + "% complete."
            case None =>
                return ""
        }
    }

    private func getSampleEntries(): ArrayList<SampleEntry> {
        let result = ArrayList<SampleEntry>()
        match (this.previewInfo) {
            case Some(info) =>
                if (info.sampleStrings.contains("Settings")) {
                    result.add(SampleEntry("Settings", info.sampleStrings["Settings"]))
                }
                if (info.sampleStrings.contains("Chats")) {
                    result.add(SampleEntry("Chats", info.sampleStrings["Chats"]))
                }
                if (info.sampleStrings.contains("Contacts")) {
                    result.add(SampleEntry("Contacts", info.sampleStrings["Contacts"]))
                }
                if (info.sampleStrings.contains("Message")) {
                    result.add(SampleEntry("Message", info.sampleStrings["Message"]))
                }
                if (info.sampleStrings.contains("Send")) {
                    result.add(SampleEntry("Send", info.sampleStrings["Send"]))
                }
            case None =>
                ()
        }
        return result
    }

    private func hasSampleEntries(): Bool {
        return this.getSampleEntries().size > 0
    }

    private func hasPreviewAndCanApply(): Bool {
        match (this.previewInfo) {
            case Some(_) =>
                return this.getCompletionScore() > 0
            case None =>
                return false
        }
    }

    public func build() {
        Column {
            if (this.isLoading) {
                Column {
                    LoadingProgress()
                        .width(40)
                        .height(40)
                    Text("Loading preview...")
                        .fontSize(15)
                        .fontColor(0x8E8E93)
                        .margin(top: 12)
                }
                .width(100.percent)
                .layoutWeight(1)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
            } else if (this.errorMessage.size > 0) {
                Column {
                    Text(this.errorMessage)
                        .fontSize(15)
                        .fontColor(0xFF3B30)
                        .textAlign(TextAlign.Center)
                }
                .width(100.percent)
                .layoutWeight(1)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
            } else {
                Column {
                    Text(this.getTitleText())
                        .fontSize(18)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(0x000000)
                        .textAlign(TextAlign.Center)
                        .margin(bottom: 12)

                    Text(this.getBodyText())
                        .fontSize(15)
                        .fontColor(0x3C3C43)
                        .textAlign(TextAlign.Center)
                        .margin(bottom: 16)

                    this.buildSampleSection()
                }
                .width(100.percent)
                .padding(16)
                .alignItems(HorizontalAlign.Center)
            }

            Row {
                Button("Cancel")
                    .fontSize(17)
                    .fontColor(0x317AFF)
                    .backgroundColor(0x00000000)
                    .layoutWeight(1)
                    .height(48)
                    .onClick({ evt => this.onClose() })

                if (this.hasPreviewAndCanApply()) {
                    Button("Change Language")
                        .fontSize(17)
                        .fontColor(0x317AFF)
                        .backgroundColor(0x00000000)
                        .layoutWeight(1)
                        .height(48)
                        .onClick({ evt =>
                            match (this.previewInfo) {
                                case Some(info) => this.onApply(info.langCode)
                                case None => ()
                            }
                        })
                }
            }
            .width(100.percent)
            .padding(left: 16, right: 16, bottom: 16)
        }
        .width(100.percent)
        .backgroundColor(0xF2F2F7)
    }

    @Builder
    func buildSampleSection(): Unit {
        if (this.hasSampleEntries()) {
            Column {
                Text("Sample translations")
                    .fontSize(14)
                    .fontColor(0x8E8E93)
                    .margin(bottom: 8)
                ForEach(this.getSampleEntries(), { entry: SampleEntry, idx: Int64 =>
                    Row {
                        Text(entry.key + ": ")
                            .fontSize(14)
                            .fontColor(0x8E8E93)
                        Text(entry.value)
                            .fontSize(14)
                            .fontColor(0x000000)
                    }
                    .width(100.percent)
                    .padding(top: 4, bottom: 4)
                })
            }
            .width(100.percent)
            .alignItems(HorizontalAlign.Start)
            .padding(12)
            .backgroundColor(0xFFFFFF)
            .borderRadius(12)
        }
    }
}

public class SampleEntry <: ToString {
    public let key: String
    public let value: String

    public init(k: String, v: String) {
        this.key = k
        this.value = v
    }

    public func toString(): String {
        return this.key
    }
}
