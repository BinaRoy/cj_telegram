package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import std.collection.ArrayList
import ohos_app_cangjie_entry.services.{getPassportService, setPendingPassportDocumentType, SecureIdRequiredType}
import ohos_app_cangjie_entry.core.mtproto.*

/**
 * PassportPage — Telegram Passport (SecureId) 主页面
 *
 * 显示授权表单：请求的文档类型列表、状态、Bot 名称、描述
 * 底部 "Authorize" 按钮
 */
@Component
public class PassportPage {
    @Consume var pageStack: NavPathStack

    @State var botName: String = "Service"
    @State var botDescription: String = "Requests your identity documents"
    @State var documentTypes: ArrayList<SecureIdRequiredType> = ArrayList<SecureIdRequiredType>()
    @State var isLoading: Bool = true
    @State var isAuthorizing: Bool = false
    @State var errorMessage: String = ""

    private var botId: Int64 = 0
    private var scope: String = ""
    private var publicKey: String = ""

    public func aboutToAppear(): Unit {
        this.loadAuthForm()
    }

    private func loadAuthForm(): Unit {
        this.isLoading = true
        this.errorMessage = ""
        let bid = this.botId
        let scp = this.scope
        let pk = this.publicKey
        let _ = spawn {
            var list = ArrayList<SecureIdRequiredType>()
            var errMsg = ""
            if (bid == 0 && scp.size == 0) {
                let demoTypes = ["personal_details", "passport", "address", "phone"]
                for (name in demoTypes) {
                    let t = SecureIdRequiredType()
                    t.typeName = name
                    list.add(t)
                }
            } else {
                let service = getPassportService()
                let formOpt = service.getSecureIdAuthForm(bid, scp, pk)
                match (formOpt) {
                    case Some(form) =>
                        for (t in form.requiredTypes) {
                            list.add(t)
                        }
                    case None =>
                        errMsg = "Failed to load authorization form"
                }
            }
            let finalList = list
            let finalErr = errMsg
            launch {
                this.documentTypes = finalList
                this.errorMessage = finalErr
                this.isLoading = false
            }
        }
    }

    public func setParams(botId: Int64, scope: String, publicKey: String): Unit {
        this.botId = botId
        this.scope = scope
        this.publicKey = publicKey
    }

    private func getTypeDisplayName(typeName: String): String {
        if (typeName == "personal_details") { return "Personal Details" }
        if (typeName == "passport") { return "Passport" }
        if (typeName == "driver_license") { return "Driver License" }
        if (typeName == "identity_card") { return "Identity Card" }
        if (typeName == "address") { return "Address" }
        if (typeName == "phone") { return "Phone" }
        if (typeName == "email") { return "Email" }
        return typeName
    }

    private func getTypeIcon(typeName: String): String {
        if (typeName == "personal_details") { return "👤" }
        if (typeName == "passport") { return "🛂" }
        if (typeName == "driver_license") { return "🚗" }
        if (typeName == "identity_card") { return "🪪" }
        if (typeName == "address") { return "📍" }
        if (typeName == "phone") { return "📱" }
        if (typeName == "email") { return "✉️" }
        return "📄"
    }

    private func onAuthorize(): Unit {
        this.isAuthorizing = true
        let bid = this.botId
        let scp = this.scope
        let pk = this.publicKey
        let _ = spawn {
            let service = getPassportService()
            let valueHashes = Array<Byte>(0, repeat: 0)
            let credentials = Array<Byte>(0, repeat: 0)
            let ok = service.acceptSecureIdAuth(bid, scp, pk, credentials, valueHashes)
            launch {
                this.isAuthorizing = false
                if (ok) {
                    this.pageStack.pop()
                } else {
                    this.errorMessage = "Authorization failed"
                }
            }
        }
    }

    private func onAddDocument(typeName: String): Unit {
        setPendingPassportDocumentType(typeName)
        this.pageStack.pushPathByName("PassportDocumentPage", "")
    }

    public func build() {
        NavDestination() {
            Column {
                Row {
                    Text("← Back")
                        .fontSize(17)
                        .fontColor(0x0088CC)
                        .onClick({ evt =>
                            this.pageStack.pop()
                        })
                    Blank()
                    Text("Telegram Passport")
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                    Blank()
                    Text("")
                        .fontSize(17)
                }
                .width(100.percent)
                .height(56)
                .padding(left: 8, right: 8)
                .backgroundColor(0xFFFFFF)
                .alignItems(VerticalAlign.Center)

                if (this.isLoading) {
                    Column {
                        LoadingProgress()
                            .width(40)
                            .height(40)
                        Text("Loading...")
                            .fontSize(15)
                            .fontColor(0x8E8E93)
                            .margin(top: 12)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .justifyContent(FlexAlign.Center)
                    .alignItems(HorizontalAlign.Center)
                } else {
                    Scroll() {
                        Column {
                            Text(this.botName)
                                .fontSize(22)
                                .fontWeight(FontWeight.Bold)
                                .margin(bottom: 8)

                            Text(this.botDescription)
                                .fontSize(15)
                                .fontColor(0x8E8E93)
                                .margin(bottom: 24)

                            if (this.errorMessage.size > 0) {
                                Text(this.errorMessage)
                                    .fontSize(14)
                                    .fontColor(0xE53935)
                                    .margin(bottom: 16)
                            }

                            Text("Requested documents")
                                .fontSize(16)
                                .fontWeight(FontWeight.Medium)
                                .margin(bottom: 12)

                            ForEach(this.documentTypes.toArray(), { item: SecureIdRequiredType, idx: Int64 =>
                                Row {
                                    Text(this.getTypeIcon(item.typeName))
                                        .fontSize(24)
                                        .margin(right: 12)
                                    Column {
                                        Text(this.getTypeDisplayName(item.typeName))
                                            .fontSize(16)
                                        Text(if (item.isProvided) { "Provided" } else { "Not provided" })
                                            .fontSize(13)
                                            .fontColor(if (item.isProvided) { 0x43A047 } else { 0x8E8E93 })
                                    }
                                    .alignItems(HorizontalAlign.Start)
                                    .layoutWeight(1)
                                    if (!item.isProvided) {
                                        Text("Add")
                                            .fontSize(14)
                                            .fontColor(0x0088CC)
                                            .onClick({ evt =>
                                                this.onAddDocument(item.typeName)
                                            })
                                    }
                                }
                                .width(100.percent)
                                .height(56)
                                .padding(left: 16, right: 16)
                                .backgroundColor(0xFFFFFF)
                                .alignItems(VerticalAlign.Center)
                            })

                            Blank()
                                .height(24)

                            Button("Authorize")
                                .fontSize(17)
                                .fontColor(0xFFFFFF)
                                .backgroundColor(0x0088CC)
                                .width(100.percent)
                                .height(48)
                                .enabled(!this.isAuthorizing)
                                .onClick({ evt =>
                                    this.onAuthorize()
                                })
                        }
                        .width(100.percent)
                        .padding(16)
                    }
                    .layoutWeight(1)
                    .scrollBar(BarState.Off)
                }
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xF2F2F7)
        }
    }
}
