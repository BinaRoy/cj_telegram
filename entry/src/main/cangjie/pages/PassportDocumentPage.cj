package ohos_app_cangjie_entry.pages

import kit.ArkUI.*
import ohos.arkui.state_macro_manage.*
import kit.PerformanceAnalysisKit.Hilog
import ohos_app_cangjie_entry.services.{getPassportService, getPendingPassportDocumentType}

/**
 * PassportDocumentPage — 文档表单页面
 *
 * 根据文档类型显示不同字段：first name, last name, DOB, document number 等
 * 照片上传占位符（stub，无实际相机集成）
 */
@Component
public class PassportDocumentPage {
    @Consume var pageStack: NavPathStack

    @State var documentType: String = "passport"
    @State var firstName: String = ""
    @State var lastName: String = ""
    @State var dateOfBirth: String = ""
    @State var documentNumber: String = ""
    @State var expiryDate: String = ""
    @State var gender: String = ""
    @State var nationality: String = ""
    @State var addressStreet1: String = ""
    @State var addressStreet2: String = ""
    @State var addressCity: String = ""
    @State var addressState: String = ""
    @State var addressPostcode: String = ""
    @State var addressCountry: String = ""
    @State var phoneNumber: String = ""
    @State var email: String = ""
    @State var isSaving: Bool = false

    public func aboutToAppear(): Unit {
        this.documentType = getPendingPassportDocumentType()
        if (this.documentType.size == 0) {
            this.documentType = "passport"
        }
    }

    private func getPageTitle(): String {
        if (this.documentType == "personal_details") { return "Personal Details" }
        if (this.documentType == "passport") { return "Passport" }
        if (this.documentType == "driver_license") { return "Driver License" }
        if (this.documentType == "identity_card") { return "Identity Card" }
        if (this.documentType == "address") { return "Address" }
        if (this.documentType == "phone") { return "Phone" }
        if (this.documentType == "email") { return "Email" }
        return "Document"
    }

    private func showPersonalFields(): Bool {
        return this.documentType == "personal_details" || this.documentType == "passport" ||
            this.documentType == "driver_license" || this.documentType == "identity_card"
    }

    private func showDocumentFields(): Bool {
        return this.documentType == "passport" || this.documentType == "driver_license" || this.documentType == "identity_card"
    }

    private func showAddressFields(): Bool {
        return this.documentType == "address"
    }

    private func showPhoneField(): Bool {
        return this.documentType == "phone"
    }

    private func showEmailField(): Bool {
        return this.documentType == "email"
    }

    private func onSave(): Unit {
        this.isSaving = true
        let _ = spawn {
            let _ = getPassportService()
            launch {
                this.isSaving = false
                this.pageStack.pop()
            }
        }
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
                    Text(this.getPageTitle())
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

                Scroll() {
                    Column {
                        if (this.showPersonalFields()) {
                            Text("First name")
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 16, bottom: 4)
                            TextInput(placeholder: "Enter first name", text: this.firstName)
                                .fontSize(16)
                                .height(44)
                                .backgroundColor(0xFFFFFF)
                                .onChange({ v: String =>
                                    this.firstName = v
                                })

                            Text("Last name")
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 16, bottom: 4)
                            TextInput(placeholder: "Enter last name", text: this.lastName)
                                .fontSize(16)
                                .height(44)
                                .backgroundColor(0xFFFFFF)
                                .onChange({ v: String =>
                                    this.lastName = v
                                })

                            Text("Date of birth")
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 16, bottom: 4)
                            TextInput(placeholder: "DD.MM.YYYY", text: this.dateOfBirth)
                                .fontSize(16)
                                .height(44)
                                .backgroundColor(0xFFFFFF)
                                .onChange({ v: String =>
                                    this.dateOfBirth = v
                                })

                            if (this.documentType != "personal_details") {
                                Text("Gender")
                                    .fontSize(14)
                                    .fontColor(0x8E8E93)
                                    .margin(top: 16, bottom: 4)
                                TextInput(placeholder: "Male / Female", text: this.gender)
                                    .fontSize(16)
                                    .height(44)
                                    .backgroundColor(0xFFFFFF)
                                    .onChange({ v: String =>
                                        this.gender = v
                                    })

                                Text("Nationality")
                                    .fontSize(14)
                                    .fontColor(0x8E8E93)
                                    .margin(top: 16, bottom: 4)
                                TextInput(placeholder: "Country code", text: this.nationality)
                                    .fontSize(16)
                                    .height(44)
                                    .backgroundColor(0xFFFFFF)
                                    .onChange({ v: String =>
                                        this.nationality = v
                                    })
                            }
                        }

                        if (this.showDocumentFields()) {
                            Text("Document number")
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 16, bottom: 4)
                            TextInput(placeholder: "Document number", text: this.documentNumber)
                                .fontSize(16)
                                .height(44)
                                .backgroundColor(0xFFFFFF)
                                .onChange({ v: String =>
                                    this.documentNumber = v
                                })

                            Text("Expiry date")
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 16, bottom: 4)
                            TextInput(placeholder: "DD.MM.YYYY", text: this.expiryDate)
                                .fontSize(16)
                                .height(44)
                                .backgroundColor(0xFFFFFF)
                                .onChange({ v: String =>
                                    this.expiryDate = v
                                })
                        }

                        if (this.showAddressFields()) {
                            Text("Street line 1")
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 16, bottom: 4)
                            TextInput(placeholder: "Street address", text: this.addressStreet1)
                                .fontSize(16)
                                .height(44)
                                .backgroundColor(0xFFFFFF)
                                .onChange({ v: String =>
                                    this.addressStreet1 = v
                                })

                            Text("City")
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 16, bottom: 4)
                            TextInput(placeholder: "City", text: this.addressCity)
                                .fontSize(16)
                                .height(44)
                                .backgroundColor(0xFFFFFF)
                                .onChange({ v: String =>
                                    this.addressCity = v
                                })

                            Text("Postcode")
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 16, bottom: 4)
                            TextInput(placeholder: "Postal code", text: this.addressPostcode)
                                .fontSize(16)
                                .height(44)
                                .backgroundColor(0xFFFFFF)
                                .onChange({ v: String =>
                                    this.addressPostcode = v
                                })

                            Text("Country")
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 16, bottom: 4)
                            TextInput(placeholder: "Country", text: this.addressCountry)
                                .fontSize(16)
                                .height(44)
                                .backgroundColor(0xFFFFFF)
                                .onChange({ v: String =>
                                    this.addressCountry = v
                                })
                        }

                        if (this.showPhoneField()) {
                            Text("Phone number")
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 16, bottom: 4)
                            TextInput(placeholder: "+1234567890", text: this.phoneNumber)
                                .fontSize(16)
                                .height(44)
                                .backgroundColor(0xFFFFFF)
                                .onChange({ v: String =>
                                    this.phoneNumber = v
                                })
                        }

                        if (this.showEmailField()) {
                            Text("Email")
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 16, bottom: 4)
                            TextInput(placeholder: "email@example.com", text: this.email)
                                .fontSize(16)
                                .height(44)
                                .backgroundColor(0xFFFFFF)
                                .onChange({ v: String =>
                                    this.email = v
                                })
                        }

                        if (this.showDocumentFields() || this.documentType == "personal_details") {
                            Text("Document photo")
                                .fontSize(14)
                                .fontColor(0x8E8E93)
                                .margin(top: 24, bottom: 4)
                            Column {
                                Text("📷")
                                    .fontSize(48)
                                Text("Tap to add photo")
                                    .fontSize(14)
                                    .fontColor(0x8E8E93)
                                    .margin(top: 8)
                            }
                            .width(100.percent)
                            .height(120)
                            .backgroundColor(0xF2F2F7)
                            .borderRadius(12)
                            .justifyContent(FlexAlign.Center)
                            .alignItems(HorizontalAlign.Center)
                            .onClick({ evt =>
                                Hilog.info(0, "CjTelegram", "Photo upload placeholder - no camera integration")
                            })
                        }

                        Button("Save")
                            .fontSize(17)
                            .fontColor(0xFFFFFF)
                            .backgroundColor(0x0088CC)
                            .width(100.percent)
                            .height(48)
                            .margin(top: 32, bottom: 24)
                            .enabled(!this.isSaving)
                            .onClick({ evt =>
                                this.onSave()
                            })
                    }
                    .width(100.percent)
                    .padding(16)
                }
                .layoutWeight(1)
                .scrollBar(BarState.Off)
            }
            .width(100.percent)
            .height(100.percent)
            .backgroundColor(0xF2F2F7)
        }
    }
}
